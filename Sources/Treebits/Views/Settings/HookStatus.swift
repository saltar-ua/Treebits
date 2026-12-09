// Treebits — HookStatus

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

let projectURL = "https://github.com/saltar-ua/Treebits"

var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev" }

/// Стан хуків агентів (вкладка «Хуки»): питаємо сам бінарник хука, він же ставить і прибирає
final class HookStatus: ObservableObject {
    struct Item { let cli: Bool; let hooked: Bool; let path: String }
    static let shared = HookStatus()
    static let agents = ["claude", "cursor", "codex", "gemini", "grok"]
    @Published var items: [String: Item] = [:]

    /// Які стани Treebits може показати для кожного агента (з того, що він повідомляє хуками).
    /// Порядок: в роботі, готово, дозвіл, питання, помилка API, хмара.
    static var coverageStates: [String] { [L("в роботі"), L("готово"), L("запит дозволу"), L("питання в чаті"), L("помилка API"), L("чекає на хмарну сесію")] }
    static let coverage: [String: [Bool]] = [
        "claude": [true, true, true, true, true, true],
        "cursor": [true, true, false, true, false, false],
        "codex":  [true, true, true, true, false, false],
        "gemini": [true, true, true, true, false, false],
        "grok":   [true, false, false, false, false, false],
    ]
    static var coverageNote: [String: String] { [
        "claude": L("Claude Code повідомляє про всі стани"),
        "cursor": L("Cursor не повідомляє про запит дозволу; помилки API й хмари не видно"),
        "codex": L("Codex: без помилок API й хмари (транскрипт не читаємо)"),
        "gemini": L("Gemini CLI: без помилок API й хмари (транскрипт не читаємо)"),
        "grok": L("Grok не має хуків: «в роботі», поки процес grok вантажить процесор"),
    ] }
    @Published var busy: String? = nil
    private let hook = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/treebits/bin/treebits-hook").path

    private func exec(_ args: [String]) -> Data {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: hook)
        p.arguments = args
        let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return Data() }
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return d
    }

    func refresh() {
        DispatchQueue.global(qos: .userInitiated).async {
            let d = self.exec(["status"])
            var m: [String: Item] = [:]
            for e in (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] ?? [] {
                guard let v = e["vendor"] as? String else { continue }
                m[v] = Item(cli: e["cli"] as? Bool ?? false, hooked: e["hooked"] as? Bool ?? false, path: e["path"] as? String ?? "")
            }
            DispatchQueue.main.async { self.items = m }
        }
    }

    func run(_ cmd: String, _ vendor: String) {
        busy = vendor
        DispatchQueue.global(qos: .userInitiated).async {
            _ = self.exec([cmd, vendor])
            DispatchQueue.main.async { self.busy = nil; self.refresh() }
        }
    }
}
