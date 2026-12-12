// Treebits — TerminalFocus

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

enum TerminalFocus {
    static let bundleIds: [String: String] = [
        "Apple_Terminal": "com.apple.Terminal",
        "iTerm.app": "com.googlecode.iterm2",
        "vscode": "com.microsoft.VSCode",
        "ghostty": "com.mitchellh.ghostty",
        "WezTerm": "com.github.wez.wezterm",
        "WarpTerminal": "dev.warp.Warp-Stable",
        "Hyper": "co.zeit.hyper",
        "Tabby": "org.tabby",
        "zed": "dev.zed.Zed",
    ]

    static func focus(_ s: Session) {
        if s.vendor == .cursor || s.vendor == .grok {
            if s.pid > 0, let app = guiAncestor(of: s.pid) {
                _ = raiseWindow(of: app, matching: s)
                bringToFront(app)
            } else if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.todesktop.230313mzl4w4u92").first {
                _ = raiseWindow(of: app, matching: s)
                bringToFront(app)
            }
            return
        }
        // Cursor / VS Code: розширення відкриває саме той термінал, а ми піднімаємо вікно цього проєкту
        if let app = Bridge.editorApp(s) {
            Bridge.send("focus", s) { res in
                if let res = res {
                    let names = Bridge.names(res).map { $0.lowercased() }
                    _ = raiseWindow(of: app) { w in
                        guard let title = axString(w, kAXTitleAttribute as String)?.lowercased() else { return false }
                        return names.contains { title.contains($0) }
                    }
                } else {
                    _ = raiseWindow(of: app, matching: s)
                }
                bringToFront(app)
            }
            return
        }
        let tp = s.termProgram ?? ""
        // 1. Terminal / iTerm2: точна вкладка за tty через AppleScript
        if let tty = s.tty {
            if tp == "Apple_Terminal", run(terminalScript(tty)) { return }
            if tp == "iTerm.app", run(itermScript(tty)) { return }
        }
        // 2. Будь-який інший застосунок: знаходимо його, піднімаємо потрібне вікно, виводимо на передній план
        var target: NSRunningApplication?
        if s.pid > 0 { target = guiAncestor(of: s.pid) }
        if target == nil, let bid = bundleIds[tp] {
            target = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first
        }
        guard let app = target else { return }
        _ = raiseWindow(of: app, matching: s)
        bringToFront(app)
    }

    /// Починаючи з macOS 14 застосунок, який сам не активний (а наш віджет навмисно не забирає фокус),
    /// не може активувати інший через NSRunningApplication.activate — тому йдемо через LaunchServices.
    static func bringToFront(_ app: NSRunningApplication) {
        app.activate(options: [])
        if let url = app.bundleURL {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg, completionHandler: nil)
        }
    }

    // MARK: Accessibility — вибір конкретного вікна

    static var askedAccessibility = false

    static func axString(_ el: AXUIElement, _ attr: String) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success, let value = v else { return nil }
        if let str = value as? String { return str }
        if let url = value as? URL { return url.absoluteString }
        return nil
    }

    static func windowMatches(_ w: AXUIElement, _ s: Session) -> Bool {
        let cwd = s.cwd
        let repo = GitWorktree.mainRepo(cwd)        // сесія у worktree: вікно може бути відкрите на основному репозиторії
        let names = [s.project, (cwd as NSString).lastPathComponent].map { $0.lowercased() }.filter { !$0.isEmpty }
        if let doc = axString(w, kAXDocumentAttribute as String), !cwd.isEmpty {
            let path = URL(string: doc)?.path ?? doc
            if path == cwd || path.hasPrefix(cwd + "/") { return true }
            if let r = repo, path == r || path.hasPrefix(r + "/") { return true }
        }
        if let title = axString(w, kAXTitleAttribute as String)?.lowercased(),
           names.contains(where: { title.contains($0) }) { return true }
        return false
    }

    static func focusedWindow(of app: NSRunningApplication) -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &v) == .success,
              let w = v, CFGetTypeID(w) == AXUIElementGetTypeID() else { return nil }
        return (w as! AXUIElement)
    }

    static func raiseWindow(of app: NSRunningApplication, matching s: Session) -> Bool {
        raiseWindow(of: app) { windowMatches($0, s) }
    }

    static func raiseWindow(of app: NSRunningApplication, where pred: (AXUIElement) -> Bool) -> Bool {
        guard AXIsProcessTrusted() else {
            if !askedAccessibility {
                askedAccessibility = true
                let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            }
            return false
        }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement], !windows.isEmpty else { return false }

        guard let win = windows.first(where: pred) ?? (windows.count == 1 ? windows[0] : nil) else { return false }
        AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(win, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(win, kAXMainAttribute as CFString, kCFBooleanTrue)
        return true
    }

    static func guiAncestor(of pid: Int32) -> NSRunningApplication? {
        var p = pid
        for _ in 0..<12 {
            if let app = NSRunningApplication(processIdentifier: p), app.activationPolicy == .regular { return app }
            guard let info = procInfo(p), info.ppid > 1 else { return nil }
            p = info.ppid
        }
        return nil
    }

    static func eval(_ source: String) -> String? {
        var err: NSDictionary?
        let r = NSAppleScript(source: source)?.executeAndReturnError(&err)
        return err == nil ? r?.stringValue : nil
    }

    @discardableResult
    static func run(_ source: String) -> Bool {
        var err: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&err)
        return err == nil
    }

    static func terminalScript(_ tty: String) -> String {
        """
        tell application "Terminal"
            activate
            repeat with w in windows
                repeat with t in tabs of w
                    if tty of t is "\(tty)" then
                        set selected of t to true
                        set index of w to 1
                        return
                    end if
                end repeat
            end repeat
        end tell
        """
    }

    static func itermScript(_ tty: String) -> String {
        """
        tell application "iTerm2"
            activate
            repeat with w in windows
                repeat with t in tabs of w
                    repeat with s in sessions of t
                        if tty of s is "\(tty)" then
                            tell w to select
                            tell t to select
                            tell s to select
                            return
                        end if
                    end repeat
                end repeat
            end repeat
        end tell
        """
    }
}
