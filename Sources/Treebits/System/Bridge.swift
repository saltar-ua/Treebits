// Treebits — Bridge

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

enum Bridge {
    static let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/treebits/cmd")
    static let editorBundles: Set<String> = [
        "com.todesktop.230313mzl4w4u92",     // Cursor
        "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders",
        "com.vscodium", "com.exafunction.windsurf",
    ]

    static func editorApp(_ s: Session) -> NSRunningApplication? {
        guard s.pid > 0, let app = TerminalFocus.guiAncestor(of: s.pid),
              let b = app.bundleIdentifier, editorBundles.contains(b) else { return nil }
        return app
    }

    static func ancestors(_ pid: Int32) -> [Int] {
        var out: [Int] = []
        var p = pid
        for _ in 0..<15 {
            guard p > 1 else { break }
            out.append(Int(p))
            guard let info = procInfo(p) else { break }
            p = info.ppid
        }
        return out
    }

    /// Пише команду для розширення і чекає відповіді від того вікна, якому належить сесія.
    static func send(_ action: String, _ s: Session, text: String? = nil, timeout: TimeInterval = 1.5,
                     completion: @escaping ([String: Any]?) -> Void) {
        guard s.pid > 0 else { completion(nil); return }
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let cmdURL = dir.appendingPathComponent("\(id).cmd.json")
        let resURL = dir.appendingPathComponent("\(id).result.json")
        // session — щоб у панелі Claude Code відкрити саме цю розмову, а не останню
        var cmd: [String: Any] = ["action": action, "ancestors": ancestors(s.pid), "session": s.id,
                                  "created": Date().timeIntervalSince1970]
        if let t = text { cmd["text"] = t }
        guard let data = try? JSONSerialization.data(withJSONObject: cmd) else { completion(nil); return }
        do { try data.write(to: cmdURL, options: .atomic) } catch { completion(nil); return }
        let deadline = Date().addingTimeInterval(timeout)
        func poll() {
            if let d = try? Data(contentsOf: resURL),
               let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                try? fm.removeItem(at: cmdURL)
                try? fm.removeItem(at: resURL)
                completion(obj)
                return
            }
            if Date() > deadline {
                try? fm.removeItem(at: cmdURL)
                completion(nil)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { poll() }
        }
        poll()
    }

    static func names(_ res: [String: Any]) -> [String] {
        var n: [String] = []
        if let w = res["workspace"] as? String, !w.isEmpty { n.append(w) }
        n.append(contentsOf: res["folders"] as? [String] ?? [])
        return n
    }
}
