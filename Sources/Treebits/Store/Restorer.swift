// Treebits — Restorer

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

enum Restorer {
    static var message: String { L("продовжуй") }

    /// Відкриває сесію і вводить текст (за замовчуванням «продовжуй») + Enter. Повертає false, якщо не вдалося.
    static func restore(_ s: Session, text: String = Restorer.message, completion: @escaping (Bool) -> Void) {
        let message = text
        if let app = Bridge.editorApp(s) {
            Bridge.send("restore", s, text: message) { res in
                guard let res = res else {
                    // розширення не відповіло — наосліп у редактор не друкуємо, лише відкриваємо сесію
                    TerminalFocus.focus(s)
                    completion(false)
                    return
                }
                if (res["mode"] as? String) == "terminal" {
                    completion((res["ok"] as? Bool) ?? false)       // текст уже в терміналі, фокус не чіпаємо
                    return
                }
                // панель розширення Claude Code: розширення сфокусувало її — піднімаємо вікно і друкуємо
                guard AXIsProcessTrusted() else { completion(false); return }
                let names = Bridge.names(res).map { $0.lowercased() }
                _ = TerminalFocus.raiseWindow(of: app) { w in
                    guard let title = TerminalFocus.axString(w, kAXTitleAttribute as String)?.lowercased() else { return false }
                    return names.contains { title.contains($0) }
                }
                TerminalFocus.bringToFront(app)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
                        completion(false); return
                    }
                    typeText(message)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { pressReturn(); completion(true) }
                }
            }
            return
        }
        guard AXIsProcessTrusted() else {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            completion(false)
            return
        }
        TerminalFocus.focus(s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            // друкуємо тільки якщо на передньому плані саме застосунок цієї сесії
            guard let front = NSWorkspace.shared.frontmostApplication, isSessionApp(front, s) else {
                completion(false)
                return
            }
            typeText(message)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                pressReturn()
                completion(true)
            }
        }
    }

    /// Відновлює кілька сесій по черзі
    static func restoreAll(_ list: [Session], done: @escaping () -> Void) {
        guard let first = list.first else { done(); return }
        restore(first) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                restoreAll(Array(list.dropFirst()), done: done)
            }
        }
    }

    static func isSessionApp(_ front: NSRunningApplication, _ s: Session) -> Bool {
        let tp = s.termProgram ?? ""
        if tp == "Apple_Terminal" { return front.bundleIdentifier == "com.apple.Terminal" }
        if tp == "iTerm.app" { return front.bundleIdentifier == "com.googlecode.iterm2" }
        if s.pid > 0, let app = TerminalFocus.guiAncestor(of: s.pid) {
            return app.processIdentifier == front.processIdentifier
        }
        return false
    }

    static func typeText(_ text: String) {
        let src = CGEventSource(stateID: .hidSystemState)
        var chars = Array(text.utf16)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: true) {
            down.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: &chars)
            down.post(tap: .cghidEventTap)
        }
        if let up = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: false) {
            up.keyboardSetUnicodeString(stringLength: chars.count, unicodeString: &chars)
            up.post(tap: .cghidEventTap)
        }
    }

    static func pressReturn() {
        let src = CGEventSource(stateID: .hidSystemState)
        CGEvent(keyboardEventSource: src, virtualKey: 36, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: src, virtualKey: 36, keyDown: false)?.post(tap: .cghidEventTap)
    }
}
