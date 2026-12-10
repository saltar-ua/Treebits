// Treebits — Transcripts

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

func gitBranch(_ cwd: String) -> String? {
    guard !cwd.isEmpty else { return nil }
    let fm = FileManager.default
    var dir = URL(fileURLWithPath: cwd)
    for _ in 0..<15 {
        let git = dir.appendingPathComponent(".git")
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: git.path, isDirectory: &isDir) {
            var head = git.appendingPathComponent("HEAD")
            if !isDir.boolValue,                                     // worktree / submodule: .git — файл
               let txt = try? String(contentsOf: git, encoding: .utf8), txt.hasPrefix("gitdir:") {
                let p = txt.dropFirst(7).trimmingCharacters(in: .whitespacesAndNewlines)
                let gitDir = p.hasPrefix("/") ? URL(fileURLWithPath: p) : dir.appendingPathComponent(p)
                head = gitDir.appendingPathComponent("HEAD")
            }
            guard let ref = try? String(contentsOf: head, encoding: .utf8) else { return nil }
            let r = ref.trimmingCharacters(in: .whitespacesAndNewlines)
            if r.hasPrefix("ref: refs/heads/") { return String(r.dropFirst(16)) }
            return String(r.prefix(7))                                 // detached HEAD
        }
        let parent = dir.deletingLastPathComponent()
        if parent.path == dir.path { break }
        dir = parent
    }
    return nil
}

/// Час останнього запису в транскриптах саб-агентів цієї сесії (<session>/subagents/*.jsonl)
func subagentActivity(_ transcript: String?) -> Date? {
    guard let t = transcript, t.hasSuffix(".jsonl") else { return nil }
    let dir = URL(fileURLWithPath: String(t.dropLast(6)))
    guard let en = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.contentModificationDateKey],
                                                  options: [.skipsHiddenFiles]) else { return nil }
    var latest: Date?
    var n = 0
    for case let url as URL in en {
        n += 1
        if n > 400 { break }
        guard url.pathExtension == "jsonl",
              let d = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
        if d > (latest ?? .distantPast) { latest = d }
    }
    return latest
}

func describeToolUse(_ tool: String, _ input: Any?) -> String {
    let i = input as? [String: Any] ?? [:]
    func file(_ key: String = "file_path") -> String {
        ((i[key] as? String) ?? "").split(separator: "/").last.map(String.init) ?? ""
    }
    func short(_ x: String, _ n: Int = 70) -> String {
        let t = x.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return t.count > n ? String(t.prefix(n)) + "…" : t
    }
    switch tool {
    case "Edit", "MultiEdit": return L("Редагує %@", "\(file())")
    case "Write": return L("Пише %@", "\(file())")
    case "Read": return L("Читає %@", "\(file())")
    case "Bash":
        if let d = i["description"] as? String, !d.isEmpty { return short(d) }
        return L("Виконує: ") + short(i["command"] as? String ?? "")
    case "Grep": return L("Шукає «%@»", "\(short(i["pattern"] as? String ?? "", 40))")
    case "Glob": return L("Шукає файли %@", "\(short(i["pattern"] as? String ?? "", 40))")
    case "WebSearch": return L("Шукає в інтернеті: %@", "\(short(i["query"] as? String ?? "", 50))")
    case "WebFetch": return L("Читає %@", "\(URL(string: i["url"] as? String ?? "")?.host ?? L("сторінку"))")
    default:
        if tool.hasPrefix("mcp__") { return "MCP: \(tool.components(separatedBy: "__").last ?? tool)" }
        return tool
    }
}

func textOf(_ content: Any?) -> String {
    if let str = content as? String { return str }
    if let arr = content as? [[String: Any]] {
        return arr.compactMap { ($0["type"] as? String) == "text" ? $0["text"] as? String : nil }.joined(separator: " ")
    }
    return ""
}

func jsonLine<S: StringProtocol>(_ line: S) -> [String: Any]? {
    (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any]
}

struct AgentFileInfo {
    let size: UInt64
    let mtime: Date
    let prompt: String
    let sessionId: String?
    let firstTS: Date?
    let endedWithText: Bool
    let activity: String?
    let model: String?
    var handedBack = false
    var lastTS: Date? = nil
    var tokens = 0
    // з <agent>.meta.json поруч
    var metaDescription: String? = nil
    var metaType: String? = nil
    var toolUseId: String? = nil
    var finished = false
}

func parseAgentFile(_ url: URL) -> AgentFileInfo? {
    let fm = FileManager.default
    guard let attrs = try? fm.attributesOfItem(atPath: url.path),
          let size = (attrs[.size] as? NSNumber)?.uint64Value,
          let mtime = attrs[.modificationDate] as? Date,
          let fh = FileHandle(forReadingAtPath: url.path) else { return nil }
    defer { try? fh.close() }

    var prompt = ""
    var sid: String?
    var firstTS: Date?
    do { let head = String(decoding: fh.readData(ofLength: 65_536), as: UTF8.self)
        for line in head.split(separator: "\n").prefix(8) {
            guard let obj = jsonLine(line) else { continue }
            if sid == nil { sid = obj["sessionId"] as? String }
            if firstTS == nil, let t = obj["timestamp"] as? String { firstTS = isoFormatter.date(from: t) }
            if (obj["type"] as? String) == "user", let msg = obj["message"] as? [String: Any] {
                prompt = textOf(msg["content"])
                break
            }
        }
    }

    fh.seek(toFileOffset: size > 65_536 ? size - 65_536 : 0)
    let tail = String(decoding: fh.readDataToEndOfFile(), as: UTF8.self)
    var endedWithText = false
    var activity: String?
    var model: String?
    var first = true
    var handedBack = false
    var lastAssistantSeen = false
    var lastTS: Date?
    var tokens = 0
    for line in tail.split(separator: "\n").reversed() {
        guard let obj = jsonLine(line) else { continue }
        let type = obj["type"] as? String
        guard type == "assistant" || type == "user" else { continue }
        if model == nil, type == "assistant", let m = (obj["message"] as? [String: Any])?["model"] as? String,
           !m.hasPrefix("<") { model = m }
        let content = (obj["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
        if first {
            first = false
            endedWithText = type == "assistant" && !content.contains { ($0["type"] as? String) == "tool_use" }
        }
        if lastTS == nil, let t = obj["timestamp"] as? String { lastTS = isoFormatter.date(from: t) }
        if !lastAssistantSeen, type == "assistant" {
            lastAssistantSeen = true
            if let u = (obj["message"] as? [String: Any])?["usage"] as? [String: Any] {
                tokens = ["input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens", "output_tokens"]
                    .reduce(0) { $0 + ((u[$1] as? Int) ?? 0) }
            }
            handedBack = content.contains { ($0["type"] as? String) == "tool_use" && ($0["name"] as? String) == "SubagentHandback" }
        }
        if activity == nil, type == "assistant", let tu = content.last(where: { ($0["type"] as? String) == "tool_use" }) {
            activity = describeToolUse(tu["name"] as? String ?? "", tu["input"])
        }
        if activity != nil && model != nil && lastAssistantSeen { break }
    }
    var info = AgentFileInfo(size: size, mtime: mtime, prompt: prompt, sessionId: sid,
                             firstTS: firstTS, endedWithText: endedWithText, activity: activity, model: model)
    info.handedBack = handedBack
    info.lastTS = lastTS
    info.tokens = tokens
    let metaURL = url.deletingPathExtension().appendingPathExtension("meta.json")
    if let md = try? Data(contentsOf: metaURL),
       let m = (try? JSONSerialization.jsonObject(with: md)) as? [String: Any] {
        info.metaDescription = (m["description"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        info.metaType = (m["agentType"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        info.toolUseId = m["toolUseId"] as? String
        info.finished = (m["finished"] as? Bool) ?? false
    }
    return info
}

/// Якщо останнє повідомлення основної розмови — помилка API, повертає її текст.
func apiErrorInTranscript(_ path: String?) -> String? {
    guard let p = path, let fh = FileHandle(forReadingAtPath: p) else { return nil }
    defer { try? fh.close() }
    let end = fh.seekToEndOfFile()
    fh.seek(toFileOffset: end > 65_536 ? end - 65_536 : 0)
    let text = String(decoding: fh.readDataToEndOfFile(), as: UTF8.self)
    for line in text.split(separator: "\n").reversed() {
        guard let obj = jsonLine(line) else { continue }
        let type = obj["type"] as? String
        guard type == "assistant" || type == "user" else { continue }      // system/summary пропускаємо
        if (obj["isSidechain"] as? Bool) == true { continue }
        guard type == "assistant", let msg = obj["message"] as? [String: Any] else { return nil }
        let txt = textOf(msg["content"]).trimmingCharacters(in: .whitespacesAndNewlines)
        if (obj["isApiErrorMessage"] as? Bool) == true || txt.hasPrefix("API Error") {
            return txt.isEmpty ? L("Помилка API") : String(txt.prefix(200))
        }
        return nil
    }
    return nil
}

/// Esc у Claude Code не викликає хук Stop — ловимо переривання з транскрипту,
/// але лише якщо воно сталося ПІСЛЯ останньої події від хуків.
func interruptedInTranscript(_ path: String, after updated: Date) -> Bool {
    guard let fh = FileHandle(forReadingAtPath: path) else { return false }
    defer { try? fh.close() }
    let end = fh.seekToEndOfFile()
    fh.seek(toFileOffset: end > 16_384 ? end - 16_384 : 0)
    let text = String(decoding: fh.readDataToEndOfFile(), as: UTF8.self)
    for line in text.split(separator: "\n").suffix(2) where line.contains("[Request interrupted by user") {
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
              let ts = obj["timestamp"] as? String, let date = isoFormatter.date(from: ts) else { return true }
        if date >= updated.addingTimeInterval(-1) { return true }
    }
    return false
}
