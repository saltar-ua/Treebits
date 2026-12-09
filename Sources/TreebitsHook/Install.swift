// TreebitsHook — встановлення, видалення й стан хуків

import Foundation
import Darwin

func install(only: String? = nil) {
    for vc in vendorConfigs where (only == nil ? vc.installed() : vc.vendor == only) {
        guard let cfg = readConfig(vc.url) else { continue }
        var root = cfg.root; let indent = cfg.indent
        var hooks = stripOurs(root["hooks"] ?? .obj([]))
        let cmd = JV.str(commandFor(vc.vendor))
        let timeout = JV.num(String(vc.timeout))
        for (event, matcher) in vc.events {
            var arr: [JV] = []
            if case let .arr(a)? = hooks[event] { arr = a }
            if vc.flat {
                arr.append(.obj([("command", cmd), ("timeout", timeout)]))
            } else {
                var entry: [(String, JV)] = []
                if let m = matcher { entry.append(("matcher", .str(m))) }
                entry.append(("hooks", .arr([.obj([("type", .str("command")), ("command", cmd), ("timeout", timeout)])])))
                arr.append(.obj(entry))
            }
            hooks.set(event, .arr(arr))
        }
        if vc.flat && root["version"] == nil { root.set("version", .num("1")) }
        root.set("hooks", hooks)
        writeConfig(root, indent, vc.url)
        print("   ✓ \(vc.vendor): \(vc.url.path.replacingOccurrences(of: home.path, with: "~"))")
    }
}

func uninstall(only: String? = nil) {
    for vc in vendorConfigs where only == nil || vc.vendor == only {
        guard FileManager.default.fileExists(atPath: vc.url.path), let cfg = readConfig(vc.url) else { continue }
        var root = cfg.root; let indent = cfg.indent
        let before = root["hooks"] ?? .obj([])
        let hooks = stripOurs(before)
        if hooks == before { continue }
        if case let .obj(kv) = hooks, kv.isEmpty { root.set("hooks", nil) } else { root.set("hooks", hooks) }
        // ~/.cursor/hooks.json, де лишилось тільки {"version":1}, створили ми — прибираємо
        if vc.flat, case let .obj(kv) = root, kv.allSatisfy({ $0.0 == "version" }) {
            try? FileManager.default.removeItem(at: vc.url)
            print(L("Прибрано %@ (лишався порожнім)", "\(vc.url.path.replacingOccurrences(of: home.path, with: "~"))"))
            continue
        }
        writeConfig(root, indent, vc.url)
        print(L("Хуки Treebits прибрано з %@", "\(vc.url.path.replacingOccurrences(of: home.path, with: "~"))"))
    }
}

/// Стан хуків для вкладки «Хуки»: JSON-масив {vendor, cli, hooked, path}
func hooked(_ vc: VendorConfig) -> Bool {
    guard let d = try? Data(contentsOf: vc.url), let root = JV.parse(d), case let .obj(events)? = root["hooks"] else { return false }
    return events.contains { _, v in
        guard case let .arr(a) = v else { return false }
        return a.contains { e in
            if (e["command"]?.string ?? "").contains(hookMarker) { return true }
            if case let .arr(hs)? = e["hooks"] { return hs.contains { ($0["command"]?.string ?? "").contains(hookMarker) } }
            return false
        }
    }
}

func printStatus() {
    let list: [[String: Any]] = vendorConfigs.map { vc in
        ["vendor": vc.vendor, "cli": vc.installed(), "hooked": hooked(vc),
         "path": vc.url.path.replacingOccurrences(of: home.path, with: "~")]
    } + [["vendor": "grok", "cli": onPath("grok"), "hooked": false, "path": ""]]
    if let d = try? JSONSerialization.data(withJSONObject: list) { print(String(decoding: d, as: UTF8.self)) }
}
