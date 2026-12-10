// Рядки транскриптів Claude Code у тому вигляді, у якому їх пише CLI (компактний JSON, слеші не екрануються).
// Синтетичні: структура скопійована з реальних транскриптів, вміст вигаданий.
// Коли Claude Code змінить формат — додай сюди новий варіант і тест на нього.

import Foundation
@testable import Treebits

enum Fixture {
    static let out = "/tmp/claude-501/-proj/sess/tasks"

    // MARK: головний агент: toolUseResult є

    /// Bash з run_in_background: true
    static let launchExplicit = #"{"type":"assistant","timestamp":"2026-12-10T10:00:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_A","name":"Bash","input":{"command":"pytest -q\nexit 0","description":"Run tests","run_in_background":true}}]}}"#
    static let resultExplicit = #"{"type":"user","timestamp":"2026-12-10T10:00:01.000Z","message":{"role":"user","content":[{"tool_use_id":"toolu_A","type":"tool_result","content":"Command running in background with ID: bAAA. Output is being written to: /tmp/claude-501/-proj/sess/tasks/bAAA.output"}]},"toolUseResult":{"stdout":"","stderr":"","interrupted":false,"backgroundTaskId":"bAAA","backgroundOutputPath":"/tmp/claude-501/-proj/sess/tasks/bAAA.output"}}"#

    /// Звичайний Bash, який Claude Code сам перевів у фон після тайм-ауту
    static let launchMoved = #"{"type":"assistant","timestamp":"2026-12-10T10:01:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_B","name":"Bash","input":{"command":"make build && make test","timeout":120000}}]}}"#
    static let resultMoved = #"{"type":"user","timestamp":"2026-12-10T10:03:00.000Z","message":{"role":"user","content":[{"tool_use_id":"toolu_B","type":"tool_result","content":"building...\nCommand was moved to the background (ID: bBBB) after running for 120s. Output is being written to: /tmp/claude-501/-proj/sess/tasks/bBBB.output. You will be notified when it completes."}]},"toolUseResult":{"stdout":"building...","stderr":"","interrupted":false,"backgroundTaskId":"bBBB","backgroundOutputPath":"/tmp/claude-501/-proj/sess/tasks/bBBB.output","timedOutAfterMs":120000}}"#

    /// Звичайний Bash, який завершився сам: його вивід лише згадує фразу про фон
    static let launchPlain = #"{"type":"assistant","timestamp":"2026-12-10T10:04:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_C","name":"Bash","input":{"command":"grep -r moved logs/"}}]}}"#
    static let resultPlain = #"{"type":"user","timestamp":"2026-12-10T10:04:01.000Z","message":{"role":"user","content":[{"tool_use_id":"toolu_C","type":"tool_result","content":"logs/a.txt: Command was moved to the background (ID: bFAKE) after running for 180s."}]},"toolUseResult":{"stdout":"logs/a.txt: Command was moved to the background (ID: bFAKE)","stderr":"","interrupted":false}}"#

    // MARK: саб-агент: toolUseResult немає, ID лише в тексті

    static let subLaunchExplicit = #"{"isSidechain":true,"type":"assistant","timestamp":"2026-12-10T11:00:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_S1","name":"Bash","input":{"command":"npm run e2e","description":"E2E suite","run_in_background":true}}]}}"#
    static let subResultExplicit = #"{"isSidechain":true,"type":"user","timestamp":"2026-12-10T11:00:01.000Z","message":{"role":"user","content":[{"tool_use_id":"toolu_S1","type":"tool_result","content":"Command running in background with ID: bS11. Output is being written to: /tmp/claude-501/-proj/sess/tasks/bS11.output. You will be notified when it completes — do not poll that file or sleep while waiting."}]}}"#

    static let subLaunchMoved = #"{"isSidechain":true,"type":"assistant","timestamp":"2026-12-10T11:05:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_S2","name":"Bash","input":{"command":"until grep -q done /tmp/x.log; do sleep 10; done","timeout":590000}}]}}"#
    /// content — масив блоків text; у виводі команди до повідомлення про фон є чужий шлях .output
    static let subResultMoved = #"{"isSidechain":true,"type":"user","timestamp":"2026-12-10T11:08:00.000Z","message":{"role":"user","content":[{"tool_use_id":"toolu_S2","type":"tool_result","content":[{"type":"text","text":"waiting on /tmp/other/bOLD.output\nCommand was moved to the background (ID: bS22) after running for 180s. Output is being written to: /tmp/claude-501/-proj/sess/tasks/bS22.output. You will be notified when it completes."}]}]}}"#

    /// Результат не Bash (наприклад, Read файлу з такою фразою) — не задача
    static let subLaunchRead = #"{"isSidechain":true,"type":"assistant","timestamp":"2026-12-10T11:09:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_S3","name":"Read","input":{"file_path":"/tmp/notes.md"}}]}}"#
    static let subResultRead = #"{"isSidechain":true,"type":"user","timestamp":"2026-12-10T11:09:01.000Z","message":{"role":"user","content":[{"tool_use_id":"toolu_S3","type":"tool_result","content":"Command running in background with ID: bREAD. Output is being written to: /tmp/r.output"}]}}"#

    // MARK: завершення

    /// Сповіщення в черзі (queue-operation), успіх
    static func notification(_ id: String, status: String, exit: Int?, at ts: String) -> String {
        let summary = exit.map { #"Background command \"x\" completed (exit code \#($0))"# } ?? #"Background command \"x\" was stopped"#
        return #"{"type":"queue-operation","operation":"enqueue","timestamp":"\#(ts)","sessionId":"sess","content":"<task-notification>\n<task-id>\#(id)</task-id>\n<tool-use-id>toolu_X</tool-use-id>\n<output-file>\#(out)/\#(id).output</output-file>\n<status>\#(status)</status>\n<summary>\#(summary)</summary>\n</task-notification>"}"#
    }

    /// Два сповіщення в одному повідомленні: у кожного свій статус і код
    static let twoNotifications = #"{"type":"user","timestamp":"2026-12-10T12:00:00.000Z","message":{"role":"user","content":"<task-notification>\n<task-id>bONE</task-id>\n<status>completed</status>\n<summary>Background command \"a\" completed (exit code 0)</summary>\n</task-notification>\n<task-notification>\n<task-id>bTWO</task-id>\n<status>failed</status>\n<summary>Background command \"b\" failed with exit code 2</summary>\n</task-notification>"}}"#

    /// Проміжне сповіщення (статус не кінцевий) — задача ще працює
    static let runningNotification = #"{"type":"user","timestamp":"2026-12-10T12:01:00.000Z","message":{"role":"user","content":"<task-notification>\n<task-id>bAAA</task-id>\n<status>running</status>\n</task-notification>"}}"#

    static let taskStop = #"{"type":"assistant","timestamp":"2026-12-10T12:02:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_K","name":"TaskStop","input":{"task_id":"bBBB"}}]}}"#
    static let killShell = #"{"type":"assistant","timestamp":"2026-12-10T12:03:00.000Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_K2","name":"KillShell","input":{"shell_id":"bS11"}}]}}"#

    // MARK: помилка API і переривання

    static let assistantText = #"{"type":"assistant","timestamp":"2026-12-10T13:00:00.000Z","message":{"role":"assistant","content":[{"type":"text","text":"Done."}]}}"#
    static let apiError = #"{"type":"assistant","isApiErrorMessage":true,"timestamp":"2026-12-10T13:01:00.000Z","message":{"role":"assistant","content":[{"type":"text","text":"API Error: Connection error."}]}}"#
    static let userPrompt = #"{"type":"user","timestamp":"2026-12-10T13:02:00.000Z","message":{"role":"user","content":"continue"}}"#
    static let sidechainText = #"{"type":"assistant","isSidechain":true,"timestamp":"2026-12-10T13:03:00.000Z","message":{"role":"assistant","content":[{"type":"text","text":"sub-agent reply"}]}}"#
    static let summaryLine = #"{"type":"summary","summary":"Fix tests","leafUuid":"u1"}"#
    static let interrupted = #"{"type":"user","timestamp":"2026-12-10T13:05:00.000Z","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#
}

/// Тимчасовий файл транскрипту; дописується порціями, як його пише Claude Code
final class TempTranscript {
    let path: String

    init(_ lines: [String] = []) {
        path = NSTemporaryDirectory() + "treebits-\(UUID().uuidString).jsonl"
        FileManager.default.createFile(atPath: path, contents: nil)
        append(lines)
    }

    deinit { try? FileManager.default.removeItem(atPath: path) }

    func append(_ lines: [String], newline: Bool = true) {
        let text = lines.joined(separator: "\n") + (newline && !lines.isEmpty ? "\n" : "")
        let fh = FileHandle(forWritingAtPath: path)!
        fh.seekToEndOfFile()
        fh.write(Data(text.utf8))
        try? fh.close()
    }
}

func date(_ iso: String) -> Date { isoFormatter.date(from: iso)! }
