// TreebitsHook — JSON конфігів зі збереженим порядком ключів

import Foundation
import Darwin

// MARK: - install / uninstall

/// JSON зі збереженим порядком ключів і числами як є: чужі конфіги змінюємо лише в наших записах
indirect enum JV: Equatable {
    case obj([(String, JV)]), arr([JV]), str(String), num(String), bool(Bool), null

    static func == (a: JV, b: JV) -> Bool {
        switch (a, b) {
        case let (.obj(x), .obj(y)): return x.count == y.count && zip(x, y).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        case let (.arr(x), .arr(y)): return x == y
        case let (.str(x), .str(y)): return x == y
        case let (.num(x), .num(y)): return x == y
        case let (.bool(x), .bool(y)): return x == y
        case (.null, .null): return true
        default: return false
        }
    }
    subscript(key: String) -> JV? {
        if case let .obj(kv) = self { return kv.first { $0.0 == key }?.1 }
        return nil
    }
    mutating func set(_ key: String, _ v: JV?) {
        guard case var .obj(kv) = self else { return }
        if let i = kv.firstIndex(where: { $0.0 == key }) {
            if let v = v { kv[i].1 = v } else { kv.remove(at: i) }
        } else if let v = v { kv.append((key, v)) }
        self = .obj(kv)
    }
    var string: String? { if case let .str(x) = self { return x }; return nil }

    // --- розбір ---
    struct Parser {
        let b: [UInt8]; var i = 0
        mutating func ws() { while i < b.count, [0x20, 0x0A, 0x0D, 0x09].contains(b[i]) { i += 1 } }
        mutating func value() throws -> JV {
            ws(); guard i < b.count else { throw E.bad }
            switch b[i] {
            case 0x7B:
                i += 1; var kv: [(String, JV)] = []; ws()
                if i < b.count, b[i] == 0x7D { i += 1; return .obj(kv) }
                while true {
                    ws(); guard case let .str(k) = try value() else { throw E.bad }
                    ws(); guard i < b.count, b[i] == 0x3A else { throw E.bad }; i += 1
                    kv.append((k, try value())); ws()
                    guard i < b.count else { throw E.bad }
                    if b[i] == 0x2C { i += 1; continue }
                    if b[i] == 0x7D { i += 1; return .obj(kv) }
                    throw E.bad
                }
            case 0x5B:
                i += 1; var a: [JV] = []; ws()
                if i < b.count, b[i] == 0x5D { i += 1; return .arr(a) }
                while true {
                    a.append(try value()); ws()
                    guard i < b.count else { throw E.bad }
                    if b[i] == 0x2C { i += 1; continue }
                    if b[i] == 0x5D { i += 1; return .arr(a) }
                    throw E.bad
                }
            case 0x22:
                let start = i; i += 1
                while i < b.count, b[i] != 0x22 { if b[i] == 0x5C { i += 1 }; i += 1 }
                guard i < b.count else { throw E.bad }; i += 1
                let raw = Data(b[start..<i])
                guard let str = (try? JSONSerialization.jsonObject(with: raw, options: .fragmentsAllowed)) as? String else { throw E.bad }
                return .str(str)
            case 0x74: i += 4; return .bool(true)
            case 0x66: i += 5; return .bool(false)
            case 0x6E: i += 4; return .null
            default:
                let start = i
                while i < b.count, "+-0123456789.eE".utf8.contains(b[i]) { i += 1 }
                guard i > start else { throw E.bad }
                return .num(String(decoding: b[start..<i], as: UTF8.self))
            }
        }
    }
    enum E: Error { case bad }
    static func parse(_ d: Data) -> JV? {
        var p = Parser(b: [UInt8](d)); guard let v = try? p.value() else { return nil }
        p.ws(); return p.i == p.b.count ? v : nil
    }

    // --- запис (відступ як у файлі) ---
    func render(_ ind: String, _ level: Int = 0) -> String {
        let pad = String(repeating: ind, count: level + 1), end = String(repeating: ind, count: level)
        switch self {
        case let .obj(kv):
            if kv.isEmpty { return "{}" }
            return "{\n" + kv.map { pad + JV.quote($0.0) + ": " + $0.1.render(ind, level + 1) }.joined(separator: ",\n") + "\n" + end + "}"
        case let .arr(a):
            if a.isEmpty { return "[]" }
            return "[\n" + a.map { pad + $0.render(ind, level + 1) }.joined(separator: ",\n") + "\n" + end + "]"
        case let .str(x): return JV.quote(x)
        case let .num(x): return x
        case let .bool(x): return x ? "true" : "false"
        case .null: return "null"
        }
    }
    static func quote(_ x: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: x, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data()
        return String(decoding: d, as: UTF8.self)
    }
}

/// Прибирає наші записи: і вкладений формат Claude/Codex/Gemini ({matcher, hooks:[{command}]}),
/// і плоский формат Cursor ({command}). Порядок решти не змінюється.
func stripOurs(_ hooks: JV) -> JV {
    guard case let .obj(events) = hooks else { return hooks }
    func ours(_ e: JV) -> Bool { (e["command"]?.string ?? "").contains(hookMarker) }
    var out: [(String, JV)] = []
    for (event, value) in events {
        guard case let .arr(arr) = value else { out.append((event, value)); continue }
        var kept: [JV] = []
        for var entry in arr {
            if ours(entry) { continue }
            if case let .arr(hs)? = entry["hooks"] {
                let rest = hs.filter { !ours($0) }
                if rest.isEmpty { continue }
                entry.set("hooks", .arr(rest))
            }
            kept.append(entry)
        }
        if !kept.isEmpty { out.append((event, .arr(kept))) }
    }
    return .obj(out)
}

/// Читає JSON-конфіг; поруч кладе копію <name>.treebits-backup. nil — файл зіпсований (тоді не чіпаємо).
func readConfig(_ url: URL) -> (root: JV, indent: String)? {
    guard let d = try? Data(contentsOf: url) else { return (.obj([]), "  ") }
    if d.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) { return (.obj([]), "  ") }
    guard let obj = JV.parse(d), case .obj = obj else {
        fputs(L("Не вдалося прочитати %@ (невалідний JSON) — нічого не змінено.\n", "\(url.path)"), stderr)
        return nil
    }
    let backup = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".treebits-backup")
    try? FileManager.default.removeItem(at: backup)
    try? FileManager.default.copyItem(at: url, to: backup)
    // відступ беремо з першого рядка з відступом
    let text = String(decoding: d, as: UTF8.self)
    var indent = "  "
    if let line = text.split(separator: "\n").dropFirst().first(where: { $0.first == " " || $0.first == "\t" }) {
        indent = String(line.prefix { $0 == " " || $0 == "\t" })
    }
    return (obj, indent)
}

func writeConfig(_ root: JV, _ indent: String, _ url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? Data((root.render(indent) + "\n").utf8).write(to: url, options: .atomic)
}
