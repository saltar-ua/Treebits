// treebits-hook — викликається хуками Claude Code і записує стан кожної сесії
// у ~/.claude/treebits/sessions/<session_id>.json
//
// Інші агенти викликають його з `--vendor codex|cursor|gemini|grok`: їхні події
// приводяться до подій Claude Code, а файл сесії отримує поле "vendor".
//
// Також: `treebits-hook install` / `treebits-hook uninstall` — додає/прибирає
// хуки в ~/.claude/settings.json і (якщо ці інструменти встановлені) у
// ~/.cursor/hooks.json, ~/.codex/hooks.json, ~/.gemini/settings.json — не чіпаючи твої інші хуки.

import Foundation
import Darwin

// MARK: - main

var args = Array(CommandLine.arguments.dropFirst())
if let k = args.firstIndex(of: "--vendor"), k + 1 < args.count {
    vendor = args[k + 1].lowercased()
    args.removeSubrange(k...(k + 1))
}
if let cmd = args.first {
    switch cmd {
    case "install": install(only: args.count > 1 ? args[1].lowercased() : nil); exit(0)
    case "uninstall": uninstall(only: args.count > 1 ? args[1].lowercased() : nil); exit(0)
    case "status": printStatus(); exit(0)
    default: break
    }
}

let stdinData = FileHandle.standardInput.readDataToEndOfFile()
let rawInput = (try? JSONSerialization.jsonObject(with: stdinData)) as? [String: Any]

// Відповідь, що нічого не змінює: Cursor і Gemini чекають JSON на stdout, Claude і Codex — нічого
switch vendor {
case "cursor", "grok":
    print((rawInput?["hook_event_name"] as? String) == "beforeSubmitPrompt" ? "{\"continue\":true}" : "{}")
case "gemini":
    print("{}")
default:
    break
}

try? FileManager.default.createDirectory(at: sessionsDir, withIntermediateDirectories: true)
guard let raw = rawInput, let (event, input) = normalize(vendor, raw),
      let sid0 = (input["session_id"] as? String) ?? (input["session_id"] as? Int).map({ String($0) }), !sid0.isEmpty
else { exit(0) }

let sid = vendor == "claude" ? sid0 : vendor + "-" + sid0
var finalInput = input
finalInput["session_id"] = sid
let safeId = sid.replacingOccurrences(of: "/", with: "_")
let sessionFile = sessionsDir.appendingPathComponent("\(safeId).json")
// Пауза з Treebits: відповідь для Claude Code (див. Control.swift)
var reply: [String: Any]?
withLock { reply = handle(event, finalInput, sessionFile) }
if let r = reply, let data = try? JSONSerialization.data(withJSONObject: r), let text = String(data: data, encoding: .utf8) {
    print(text)
}
exit(0)
