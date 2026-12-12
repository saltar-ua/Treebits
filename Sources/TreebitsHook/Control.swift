// TreebitsHook — пауза з Treebits
//
// Застосунок пише ~/.claude/treebits/control/<session_id>.json:
//   {"session": "pause" | "stop", "agents": {"<agent_id>": "pause"}}
// Хук читає його на кожному кроці й відповідає Claude Code:
//   • головний агент: після кроку, що вже виконується, — {"continue": false} (Claude зупиняється, Stop не надходить);
//     перед новим кроком — відмова + {"continue": false} (крок не виконується);
//   • саб-агент (у вхідних даних є agent_id): перед новим кроком — відмова з поясненням; саб-агент зупиняється
//     й звітує головному агенту, що його поставили на паузу. Головний агент працює далі, якщо пауза лише для саб-агента.
// «stop» — сесію заморожено сигналом; хук її не бачить (процес стоїть), тож тут нічого не робить.

import Foundation

/// Змінна, щоб тести могли підставити тимчасову папку
var controlDir = baseDir.appendingPathComponent("control")

func controlFile(_ sid: String) -> URL {
    controlDir.appendingPathComponent(sid.replacingOccurrences(of: "/", with: "_") + ".json")
}

func loadControl(_ sid: String) -> [String: Any] {
    guard let data = try? Data(contentsOf: controlFile(sid)),
          let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
    return d
}

/// Пояснення для моделі (англійською, як і решта службових повідомлень Claude Code)
let pauseReason = "Paused by the user in Treebits. Do not call any more tools: stop now and briefly report what is done and what is left."

enum PauseTarget: Equatable { case main, agent(String) }

/// Що відповісти Claude Code на цю подію, щоб виконати паузу; nil — не втручатися
func pauseDecision(_ event: String, _ input: [String: Any], _ control: [String: Any]) -> (output: [String: Any], target: PauseTarget)? {
    guard event == "PreToolUse" || event == "PostToolUse" else { return nil }
    let sessionPause = (control["session"] as? String) == "pause"
    let agents = control["agents"] as? [String: String] ?? [:]
    if let aid = input["agent_id"] as? String, !aid.isEmpty {
        guard event == "PreToolUse", sessionPause || agents[aid] == "pause" else { return nil }
        return (["hookSpecificOutput": ["hookEventName": "PreToolUse", "permissionDecision": "deny",
                                        "permissionDecisionReason": pauseReason]], .agent(aid))
    }
    guard sessionPause else { return nil }
    var out: [String: Any] = ["continue": false, "stopReason": L("Поставлено на паузу в Treebits")]
    if event == "PreToolUse" {
        out["hookSpecificOutput"] = ["hookEventName": "PreToolUse", "permissionDecision": "deny", "permissionDecisionReason": pauseReason]
    }
    return (out, .main)
}

/// Новий промпт людини знімає паузу сесії: вона знову працює
func clearSessionPause(_ sid: String) {
    var c = loadControl(sid)
    guard (c["session"] as? String) == "pause" else { return }
    c["session"] = nil
    let url = controlFile(sid)
    if (c["agents"] as? [String: String] ?? [:]).isEmpty {
        try? FileManager.default.removeItem(at: url)
    } else if let data = try? JSONSerialization.data(withJSONObject: c) {
        try? data.write(to: url, options: .atomic)
    }
}
