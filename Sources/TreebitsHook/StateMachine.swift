// TreebitsHook — машина станів сесії

import Foundation
import Darwin

// MARK: - Машина станів
// working  — синій (верх): Claude працює, у т.ч. чекає на саб-агентів
// done     — зелений (верх): зробив роботу (були зміни файлів / команди), всі саб-агенти завершились
// blocked  — червоний (середина): блокуюче питання — запит дозволу, AskUserQuestion, MCP-діалог
// info     — жовтий (середина): підготував план або відповів/спитав у чаті без змін
// idle     — сірий (низ): неактивна

let workTools: Set<String> = [
    "Edit", "Write", "MultiEdit", "NotebookEdit", "Bash",                       // Claude Code
    "apply_patch", "shell", "local_shell", "exec_command", "write_stdin",     // Codex
    "Shell", "Delete", "StrReplace", "edit_file", "search_replace", "write", "run_terminal_cmd", // Cursor
    "run_shell_command", "write_file", "replace",                              // Gemini CLI
]

func lastParagraphQuestion(_ text: String?) -> String? {
    guard let full = text?.trimmingCharacters(in: .whitespacesAndNewlines), !full.isEmpty else { return nil }
    let last = full.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }.last ?? full
    let stripped = last.trimmingCharacters(in: CharacterSet(charactersIn: " *_`)»\"'\n"))
    return (stripped.hasSuffix("?") || stripped.hasSuffix("？")) ? String(last.prefix(300)) : nil
}

func finalState(_ s: [String: Any]) -> (String, String?) {
    if (s["vendor"] as? String ?? "claude") != "claude" {
        if let q = lastParagraphQuestion(s["last_message"] as? String) { return ("info", q) }
        if (s["did_work"] as? Bool) == true { return ("done", nil) }
        return ("info", nil)
    }
    if let q = trailingQuestion(s["transcript_path"] as? String) { return ("info", q) }
    if (s["did_work"] as? Bool) == true { return ("done", nil) }
    return ("info", nil)
}

/// Обробляє подію й оновлює файл сесії. Повертає відповідь для Claude Code (JSON на stdout) або nil.
@discardableResult
func handle(_ event: String, _ input: [String: Any], _ file: URL) -> [String: Any]? {
    if event == "SessionEnd" {
        try? FileManager.default.removeItem(at: file)
        return nil
    }
    let now = Date().timeIntervalSince1970
    var s = load(file) ?? [:]
    if s.isEmpty {
        s["started_at"] = now
        s["state"] = "idle"
        s["pending"] = 0
        s["main_stopped"] = true
    }
    s["session_id"] = input["session_id"]
    if let cwd = input["cwd"] as? String { s["cwd"] = cwd }
    if let t = input["transcript_path"] as? String { s["transcript_path"] = t }
    s["vendor"] = vendor
    // сесія, якою керує хмарна розмова (Remote Control з Claude Desktop)
    if vendor == "claude", let v = ProcessInfo.processInfo.environment["CLAUDE_BRIDGE_REATTACH_SESSION"], !v.isEmpty {
        s["remote"] = true
    }
    if let m = input["model"] as? String, !m.isEmpty, vendor != "claude" { s["model"] = m }
    if vendor == "cursor" || vendor == "grok" {
        // хуки запускає допоміжний процес, який може жити недовго; беремо головний процес застосунку
        var pid = getppid(), top = pid
        for _ in 0..<12 {
            guard pid > 1, let p = procInfo(pid) else { break }
            top = pid
            if p.ppid <= 1 { break }
            pid = p.ppid
        }
        s["claude_pid"] = Int(top)
    } else if s["claude_pid"] == nil || event == "SessionStart" {
        let c = findClaude()
        s["claude_pid"] = Int(c.pid)
        if let tty = c.tty { s["tty"] = tty }
    }
    if let tp = ProcessInfo.processInfo.environment["TERM_PROGRAM"] { s["term_program"] = tp }

    var state = s["state"] as? String ?? "idle"
    let oldState = state
    var pending = s["pending"] as? Int ?? 0
    var mainStopped = s["main_stopped"] as? Bool ?? true
    var question = s["question"] as? String
    let sid = input["session_id"] as? String ?? ""
    let control = vendor == "claude" && !sid.isEmpty ? loadControl(sid) : [:]
    let decision = vendor == "claude" ? pauseDecision(event, input, control) : nil

    switch event {
    case "SessionStart":
        let source = input["source"] as? String ?? "startup"
        if source != "compact" {
            state = "idle"; pending = 0; mainStopped = true; question = nil
            s["last_prompt"] = nil; s["did_work"] = false; s["last_tool"] = nil
            s["first_prompt"] = nil; s["title"] = nil; s["task_started_at"] = nil; s["task_duration"] = nil
            s["activity"] = nil; s["current_todo"] = nil; s["last_done_todo"] = nil; s["tasks"] = nil
            s["subagents"] = nil
        }

    case "UserPromptSubmit":
        let prompt = String(((input["prompt"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        // службові повідомлення (від агентів, нотифікації фонових задач) — не новий промпт людини,
        // а продовження тієї самої задачі: зроблене й час початку не скидаємо
        let injected = ["<agent-message", "<task-notification", "<system-reminder", "<teammate-message"]
            .contains { prompt.hasPrefix($0) }
        s["awaiting_cloud"] = false
        state = "working"; mainStopped = false; question = nil
        if vendor != "claude" { pending = 0; s["last_message"] = nil }
        s["activity"] = L("Думає…")
        s["paused_at"] = nil
        if !injected {
            clearSessionPause(sid)                  // людина сама написала в сесію — пауза знята
            s["did_work"] = false
            s["task_started_at"] = now
            s["task_duration"] = nil
            s["current_todo"] = nil
            if !prompt.isEmpty {
                s["last_prompt"] = prompt
                if s["first_prompt"] == nil { s["first_prompt"] = prompt }
            }
        }

    case "PreToolUse":
        let tool = input["tool_name"] as? String ?? ""
        s["last_tool"] = tool
        if workTools.contains(tool) { s["did_work"] = true }
        trackTodos(tool, input["tool_input"], &s)
        if tool != "AskUserQuestion" && tool != "ExitPlanMode" {
            s["activity"] = describeTool(tool, input["tool_input"])
        }
        switch tool {
        case "Task", "Agent":
            pending += 1; state = "working"; question = nil
            let ti = input["tool_input"] as? [String: Any] ?? [:]
            var subs = s["subagents"] as? [[String: Any]] ?? []
            subs.append([
                "id": (input["tool_use_id"] as? String) ?? "\(now)",
                "description": ti["description"] as? String ?? "",
                "type": ti["subagent_type"] as? String ?? "",
                "prompt": String((ti["prompt"] as? String ?? "").prefix(300)),
                "started_at": now,
                "background": (ti["run_in_background"] as? Bool) ?? false,
            ])
            s["subagents"] = Array(subs.suffix(30))
        case "AskUserQuestion":
            state = "blocked"
            question = askQuestionText(input["tool_input"]) ?? L("Claude ставить тобі питання")
        case "ExitPlanMode":
            state = "info"; question = L("План готовий — переглянь і підтверди")
        default:
            state = "working"; question = nil
        }

    case "PostToolUse":
        if state == "blocked" || state == "info" { state = "working"; question = nil }
        // звіт у хмарну розмову: після нього сесія чекатиме на хмару
        // фіолетовий лише якщо звіт закінчується питанням до людини; інакше звіт — це кінець задачі
        if (input["tool_name"] as? String ?? "").hasSuffix("claude-code-remote__send_message") {
            let msg = (input["tool_input"] as? [String: Any])?["message"] as? String
            s["awaiting_cloud"] = lastParagraphQuestion(msg) != nil
        } else {
            s["awaiting_cloud"] = false
        }

    // Інші агенти: інструмент уже виконано (Cursor повідомляє лише «після»)
    case "ToolDone":
        let tool = input["tool_name"] as? String ?? ""
        s["last_tool"] = tool
        if workTools.contains(tool) { s["did_work"] = true }
        trackTodos(tool, input["tool_input"], &s)
        s["activity"] = describeTool(tool, input["tool_input"])
        if !mainStopped { state = "working"; question = nil }

    case "Thinking":
        if !mainStopped { state = "working"; question = nil; s["activity"] = L("Думає…") }

    case "AgentText":
        if let t = input["text"] as? String { s["last_message"] = String(t.suffix(2000)) }

    case "SubagentStart":
        pending += 1; state = "working"; question = nil

    case "Notification":
        let type = input["notification_type"] as? String
        let msg = input["message"] as? String ?? ""
        let isIdle = type == "idle_prompt" || (type == nil && msg.lowercased().contains("waiting for your input"))
        let isAsk = type == "permission_prompt" || type == "elicitation_dialog" || (type == nil && !isIdle)
        let planPending = (s["last_tool"] as? String) == "ExitPlanMode" && state == "info"
        if isAsk && !planPending {
            state = "blocked"; question = msg.isEmpty ? L("Потрібен твій дозвіл") : msg
        }

    case "Stop":
        mainStopped = true
        if let t = input["last_message"] as? String { s["last_message"] = String(t.suffix(2000)) }
        if pending == 0 { s["activity"] = nil }
        let status = input["status"] as? String
        if status == "aborted" {
            state = "idle"; question = nil; pending = 0
        } else if status == "error" {
            state = "info"; question = L("Зупинився з помилкою"); pending = 0
        } else if pending > 0 {
            state = "working"                       // ще працюють фонові саб-агенти
        } else {
            (state, question) = finalState(s)
            clearSessionPause(sid)                  // задача закінчилась раніше, ніж спрацювала пауза
        }

    case "SubagentStop":
        pending = max(0, pending - 1)
        if pending == 0 && mainStopped && state == "working" { (state, question) = finalState(s) }

    default:
        break
    }

    // Пауза: головний агент зупиняється після цього кроку (Stop від Claude Code тоді не надходить),
    // саб-агент — перед наступним. Стан «paused» тримається, доки не прийде новий промпт.
    switch decision?.target {
    case .main?:
        state = "paused"; mainStopped = true; question = nil
        if s["paused_at"] == nil { s["paused_at"] = now }
    case .agent(let aid)?:
        var list = s["paused_agents"] as? [String] ?? []
        if !list.contains(aid) { list.append(aid) }
        s["paused_agents"] = Array(list.suffix(30))
        if oldState == "paused" { state = "paused" }
    case nil:
        if oldState == "paused" && event != "UserPromptSubmit" && event != "SessionStart" { state = "paused" }
    }

    if vendor == "claude" {
        if ["PostToolUse", "Stop", "SubagentStop", "Notification"].contains(event) { updateUsage(&s) }
        if event == "Stop", let t = sessionTitle(s["transcript_path"] as? String) { s["title"] = t }
    }

    if state != oldState || s["state_since"] == nil {
        s["state_since"] = now
        if (state == "done" || state == "info"), let started = s["task_started_at"] as? Double {
            s["task_duration"] = now - started
        }
    }
    s["state"] = state
    s["pending"] = pending
    s["main_stopped"] = mainStopped
    s["question"] = question
    s["updated_at"] = now
    save(s, to: file)
    return decision?.output
}
