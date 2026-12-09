// TreebitsHook — агенти: куди й які хуки ставимо

import Foundation
import Darwin

func commandFor(_ vendor: String) -> String {
    let path = baseDir.appendingPathComponent("bin/treebits-hook").path
    let exe = path.contains(" ") ? "\"" + path + "\"" : path
    return vendor == "claude" ? exe : exe + " --vendor " + vendor
}

func onPath(_ name: String) -> Bool {
    let dirs = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        + ["/opt/homebrew/bin", "/usr/local/bin", home.appendingPathComponent(".local/bin").path,
           home.appendingPathComponent(".npm-global/bin").path, home.appendingPathComponent(".bun/bin").path]
    return dirs.contains { FileManager.default.isExecutableFile(atPath: $0 + "/" + name) }
}

struct VendorConfig {
    let vendor: String
    let url: URL
    let flat: Bool                       // Cursor: {"version":1,"hooks":{event:[{command}]}}
    let events: [(String, String?)]      // подія, matcher
    let timeout: Int
    let installed: () -> Bool
}

let vendorConfigs: [VendorConfig] = [
    VendorConfig(vendor: "claude", url: settingsURL, flat: false,
                 events: [("SessionStart", nil), ("SessionEnd", nil), ("UserPromptSubmit", nil),
                          ("PreToolUse", "*"), ("PostToolUse", "*"), ("Notification", nil),
                          ("Stop", nil), ("SubagentStop", nil)],
                 timeout: 10, installed: { true }),
    // Лише події, що нічого не дозволяють і не блокують (preToolUse / beforeShellExecution не реєструємо)
    VendorConfig(vendor: "cursor", url: home.appendingPathComponent(".cursor/hooks.json"), flat: true,
                 events: ["sessionStart", "sessionEnd", "beforeSubmitPrompt", "postToolUse", "postToolUseFailure",
                          "afterShellExecution", "afterMCPExecution", "afterFileEdit", "afterAgentThought",
                          "afterAgentResponse", "stop"].map { ($0, nil) },
                 timeout: 10,
                 installed: {
                     FileManager.default.fileExists(atPath: home.appendingPathComponent(".cursor").path)
                         || FileManager.default.fileExists(atPath: "/Applications/Cursor.app") || onPath("cursor-agent")
                 }),
    VendorConfig(vendor: "codex", url: home.appendingPathComponent(".codex/hooks.json"), flat: false,
                 events: [("SessionStart", nil), ("SessionEnd", nil), ("UserPromptSubmit", nil), ("PreToolUse", nil),
                          ("PermissionRequest", nil), ("PostToolUse", nil), ("Stop", nil),
                          ("SubagentStart", nil), ("SubagentStop", nil), ("Interrupt", nil)],
                 timeout: 10,
                 installed: { FileManager.default.fileExists(atPath: home.appendingPathComponent(".codex").path) || onPath("codex") }),
    VendorConfig(vendor: "gemini", url: home.appendingPathComponent(".gemini/settings.json"), flat: false,
                 events: [("SessionStart", nil), ("SessionEnd", nil), ("BeforeAgent", nil), ("AfterAgent", nil),
                          ("BeforeTool", ".*"), ("AfterTool", ".*"), ("Notification", nil)],
                 timeout: 10_000,
                 installed: { onPath("gemini") }),
]

/// only: лише цей агент (вкладка «Хуки» в застосунку) — ставиться, навіть якщо CLI не знайдено
