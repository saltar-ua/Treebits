// TreebitsHook — події інших агентів → події Claude Code

import Foundation
import Darwin

// MARK: - Інші агенти → події Claude Code

/// Повертає (подія, вхід у форматі Claude Code) або nil, якщо подію ігноруємо
func normalize(_ vendor: String, _ raw: [String: Any]) -> (String, [String: Any])? {
    var input = raw
    guard let ev = raw["hook_event_name"] as? String else { return nil }
    switch vendor {
    case "claude":
        // Cursor також запускає хуки з ~/.claude/settings.json («сторонні хуки») — це агент Cursor,
        // його сесію вже веде хук з ~/.cursor/hooks.json
        if raw["cursor_version"] != nil || raw["conversation_id"] != nil { return nil }
        return (ev, input)
    case "codex":
        switch ev {
        case "PermissionRequest":
            input["notification_type"] = "permission_prompt"
            input["message"] = L("Потрібен дозвіл: ") + (raw["tool_name"] as? String ?? L("інструмент"))
            return ("Notification", input)
        case "PreToolUse", "PostToolUse":
            return (ev == "PreToolUse" ? "ToolDone" : "PostToolUse", input)
        case "Stop":
            input["last_message"] = raw["last_assistant_message"]
            return ("Stop", input)
        case "Interrupt":
            input["status"] = "aborted"
            return ("Stop", input)
        default:
            return (ev, input)
        }
    case "gemini":
        switch ev {
        case "BeforeAgent": return ("UserPromptSubmit", input)
        case "BeforeTool": return ("ToolDone", input)
        case "AfterTool": return ("PostToolUse", input)
        case "AfterAgent":
            input["last_message"] = raw["prompt_response"]
            return ("Stop", input)
        case "Notification":
            input["notification_type"] = "permission_prompt"
            return ("Notification", input)
        case "SessionStart", "SessionEnd": return (ev, input)
        default: return nil
        }
    default:                                         // cursor, grok (той самий формат hooks.json)
        if input["session_id"] == nil { input["session_id"] = raw["conversation_id"] }
        if input["cwd"] == nil, let roots = raw["workspace_roots"] as? [String], let r = roots.first {
            input["cwd"] = r.hasPrefix("file://") ? (URL(string: r)?.path ?? r) : r
        }
        input["transcript_path"] = nil
        switch ev {
        case "sessionStart": return ("SessionStart", input)
        case "sessionEnd": return ("SessionEnd", input)
        case "beforeSubmitPrompt": return ("UserPromptSubmit", input)
        case "postToolUse", "postToolUseFailure": return ("ToolDone", input)
        case "afterShellExecution":
            input["tool_name"] = "Shell"; input["tool_input"] = ["command": raw["command"] ?? ""]
            return ("ToolDone", input)
        case "afterMCPExecution":
            input["tool_name"] = "mcp__" + (raw["server"] as? String ?? "mcp") + "__" + (raw["tool_name"] as? String ?? "")
            return ("ToolDone", input)
        case "afterFileEdit":
            input["tool_name"] = "Edit"; input["tool_input"] = ["file_path": raw["file_path"] ?? ""]
            return ("ToolDone", input)
        case "afterAgentThought": return ("Thinking", input)
        case "afterAgentResponse":
            input["text"] = raw["text"] ?? raw["response"]
            return ("AgentText", input)
        case "stop": return ("Stop", input)
        default: return nil
        }
    }
}
