import XCTest
@testable import TreebitsHook

/// Переходи станів у файлі сесії від подій хуків Claude Code
final class StateMachineTests: XCTestCase {
    private var file: URL!

    override func setUp() {
        vendor = "claude"
        file = URL(fileURLWithPath: NSTemporaryDirectory() + "treebits-hook-\(UUID().uuidString).json")
        // claude_pid уже відомий — хук не шукатиме процес
        TreebitsHook.save(["claude_pid": 1, "state": "idle", "pending": 0, "main_stopped": true], to: file)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: file) }

    private func send(_ event: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        handle(event, ["session_id": "s1", "cwd": "/tmp/p"].merging(extra) { _, b in b }, file)
        return TreebitsHook.load(file) ?? [:]
    }

    func testBashInBackgroundThenStopIsDone() {
        _ = send("UserPromptSubmit", ["prompt": "run the full suite"])
        _ = send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "pytest", "run_in_background": true]])
        _ = send("PostToolUse", ["tool_name": "Bash"])
        XCTAssertEqual(send("Stop")["state"] as? String, "done")
    }

    func testTextOnlyAnswerIsInChat() {
        _ = send("UserPromptSubmit", ["prompt": "what next?"])
        XCTAssertEqual(send("Stop")["state"] as? String, "info")
    }

    func testTaskNotificationContinuesTheSameTask() {
        _ = send("UserPromptSubmit", ["prompt": "run the full suite"])
        let started = TreebitsHook.load(file)?["task_started_at"] as? Double
        _ = send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "pytest"]])
        _ = send("Stop")

        // фонова задача завершилась — Claude Code передає сповіщення як промпт
        let s = send("UserPromptSubmit", ["prompt": "<task-notification>\n<task-id>b1</task-id>\n<status>completed</status>\n</task-notification>"])
        XCTAssertEqual(s["state"] as? String, "working")
        XCTAssertEqual(s["did_work"] as? Bool, true, "зроблене до сповіщення не скидається")
        XCTAssertEqual(s["task_started_at"] as? Double, started, "це та сама задача")
        XCTAssertEqual(s["last_prompt"] as? String, "run the full suite", "службовий текст — не промпт людини")

        XCTAssertEqual(send("Stop")["state"] as? String, "done", "відповідь текстом після сповіщення — все одно «готово»")
    }

    func testNewHumanPromptStartsANewTask() {
        _ = send("UserPromptSubmit", ["prompt": "first"])
        _ = send("PreToolUse", ["tool_name": "Edit", "tool_input": ["file_path": "/tmp/a"]])
        _ = send("Stop")
        let s = send("UserPromptSubmit", ["prompt": "second"])
        XCTAssertEqual(s["did_work"] as? Bool, false)
        XCTAssertEqual(s["last_prompt"] as? String, "second")
        XCTAssertEqual(s["first_prompt"] as? String, "first")
    }

    func testCursorReadNamesTheFile() {
        XCTAssertTrue(describeTool("Read", ["target_file": "/p/src/README.md"]).hasSuffix("README.md"))
        XCTAssertTrue(describeTool("Read", ["file_path": "/p/a.swift"]).hasSuffix("a.swift"))
    }
}
