// TreebitsHook — опис дій інструментів і задач

import Foundation
import Darwin

// MARK: - Що саме робить Claude

extension String {
    func ifEmptyStr(_ f: String) -> String { isEmpty ? f : self }
}

func describeTool(_ tool: String, _ input: Any?) -> String {
    let i = input as? [String: Any] ?? [:]
    func file(_ key: String = "file_path") -> String {
        // Cursor називає шлях target_file (read_file, edit_file) або path
        let raw = (i[key] as? String) ?? (key == "file_path" ? (i["path"] as? String) ?? (i["target_file"] as? String) : nil) ?? ""
        return raw.split(separator: "/").last.map(String.init) ?? ""
    }
    func short(_ x: String, _ n: Int = 70) -> String {
        let t = x.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return t.count > n ? String(t.prefix(n)) + "…" : t
    }
    switch tool {
    case "Edit", "MultiEdit", "StrReplace": return L("Редагує %@", "\(file())")
    case "Write": return L("Пише %@", "\(file())")
    case "NotebookEdit": return L("Редагує %@", "\(file("notebook_path"))")
    case "Read", "read_file": return L("Читає %@", "\(file())")
    case "write_file": return L("Пише %@", "\(file())")
    case "replace", "edit_file", "search_replace", "apply_patch": return L("Редагує %@", "\(file().ifEmptyStr(L("файли")))")
    case "Shell", "shell", "local_shell", "exec_command", "run_shell_command", "run_terminal_cmd":
        if let d = i["description"] as? String, !d.isEmpty { return short(d) }
        let cmd = (i["command"] as? String) ?? ((i["command"] as? [String])?.joined(separator: " ")) ?? ""
        return L("Виконує: ") + short(cmd)
    case "Bash":
        if let d = i["description"] as? String, !d.isEmpty { return short(d) }
        return L("Виконує: ") + short(i["command"] as? String ?? "")
    case "Grep": return L("Шукає «%@»", "\(short(i["pattern"] as? String ?? "", 40))")
    case "Glob":
        let pat = (i["pattern"] as? String) ?? (i["glob_pattern"] as? String) ?? ""
        return L("Шукає файли %@", "\(short(pat, 40))")
    case "WebSearch": return L("Шукає в інтернеті: %@", "\(short(i["query"] as? String ?? "", 50))")
    case "WebFetch": return L("Читає %@", "\(URL(string: i["url"] as? String ?? "")?.host ?? L("сторінку"))")
    case "Task", "Agent":
        return L("Саб-агент: ") + short((i["description"] as? String) ?? (i["subagent_type"] as? String) ?? "", 60)
    case "TodoWrite", "TaskCreate", "TaskUpdate", "TaskList", "TaskGet": return L("Планує задачі")
    default:
        if tool.hasPrefix("mcp__") {
            let parts = tool.components(separatedBy: "__")
            return "MCP \(parts.count > 2 ? parts[1] : ""): \(parts.last ?? "")"
        }
        return tool
    }
}

/// Відстежує поточний пункт списку задач Claude (TodoWrite або TaskCreate/TaskUpdate)
func trackTodos(_ tool: String, _ input: Any?, _ s: inout [String: Any]) {
    guard let i = input as? [String: Any] else { return }
    switch tool {
    case "TodoWrite":
        let todos = i["todos"] as? [[String: Any]] ?? []
        if let cur = todos.first(where: { ($0["status"] as? String) == "in_progress" }) {
            s["current_todo"] = (cur["activeForm"] as? String) ?? (cur["content"] as? String)
        } else {
            s["current_todo"] = nil
        }
        if let done = todos.last(where: { ($0["status"] as? String) == "completed" }) {
            s["last_done_todo"] = done["content"] as? String
        }
    case "TaskCreate":
        var tasks = s["tasks"] as? [[String: Any]] ?? []
        tasks.append(["subject": i["subject"] as? String ?? "", "activeForm": i["activeForm"] as? String ?? ""])
        s["tasks"] = Array(tasks.suffix(100))
    case "TaskUpdate":
        let tasks = s["tasks"] as? [[String: Any]] ?? []
        var known: [String: Any] = [:]
        if let idStr = (i["taskId"] as? String) ?? (i["taskId"] as? Int).map({ String($0) }),
           let n = Int(idStr), n >= 1, n <= tasks.count {
            known = tasks[n - 1]
        }
        let subject = (i["subject"] as? String) ?? (known["subject"] as? String)
        let active = (i["activeForm"] as? String) ?? (known["activeForm"] as? String)
        switch i["status"] as? String {
        case "in_progress":
            let a = (active?.isEmpty == false) ? active : subject
            if let a = a, !a.isEmpty { s["current_todo"] = a }
        case "completed":
            if let sub = subject, !sub.isEmpty { s["last_done_todo"] = sub }
            s["current_todo"] = nil
        default: break
        }
    default: break
    }
}
