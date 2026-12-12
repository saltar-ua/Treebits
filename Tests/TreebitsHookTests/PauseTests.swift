import XCTest
@testable import TreebitsHook

/// Пауза з Treebits: що хук відповідає Claude Code і який стан пише у файл сесії
final class PauseTests: XCTestCase {
    private var file: URL!
    private var savedControlDir: URL!

    override func setUp() {
        vendor = "claude"
        savedControlDir = controlDir
        controlDir = URL(fileURLWithPath: NSTemporaryDirectory() + "treebits-control-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: controlDir, withIntermediateDirectories: true)
        file = URL(fileURLWithPath: NSTemporaryDirectory() + "treebits-hook-\(UUID().uuidString).json")
        TreebitsHook.save(["claude_pid": 1, "state": "idle", "pending": 0, "main_stopped": true], to: file)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: file)
        try? FileManager.default.removeItem(at: controlDir)
        controlDir = savedControlDir
    }

    private func control(_ c: [String: Any]) {
        try! JSONSerialization.data(withJSONObject: c).write(to: controlFile("s1"))
    }

    @discardableResult
    private func send(_ event: String, _ extra: [String: Any] = [:]) -> (reply: [String: Any]?, state: [String: Any]) {
        let r = handle(event, ["session_id": "s1", "cwd": "/tmp/p"].merging(extra) { _, b in b }, file)
        return (r, TreebitsHook.load(file) ?? [:])
    }

    private func denied(_ r: [String: Any]?) -> Bool {
        ((r?["hookSpecificOutput"] as? [String: Any])?["permissionDecision"] as? String) == "deny"
    }

    func testNoControlFileNoReply() {
        send("UserPromptSubmit", ["prompt": "go"])
        XCTAssertNil(send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "ls"]]).reply)
        XCTAssertNil(send("PostToolUse", ["tool_name": "Bash"]).reply)
    }

    func testSessionPauseStopsAfterTheRunningStep() {
        send("UserPromptSubmit", ["prompt": "go"])
        send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "pytest"]])
        control(["session": "pause"])
        // крок, що вже виконується, доробився — далі Claude не продовжує
        let after = send("PostToolUse", ["tool_name": "Bash"])
        XCTAssertEqual(after.reply?["continue"] as? Bool, false)
        XCTAssertFalse(denied(after.reply), "крок уже виконано — відмовляти нема чого")
        XCTAssertEqual(after.state["state"] as? String, "paused")
        XCTAssertNotNil(after.state["paused_at"])
    }

    func testSessionPauseBeforeANewStepDeniesIt() {
        send("UserPromptSubmit", ["prompt": "go"])
        control(["session": "pause"])
        let r = send("PreToolUse", ["tool_name": "Edit", "tool_input": ["file_path": "/tmp/a"]])
        XCTAssertTrue(denied(r.reply), "новий крок не виконується")
        XCTAssertEqual(r.reply?["continue"] as? Bool, false)
        XCTAssertEqual(r.state["state"] as? String, "paused")
    }

    func testSessionPauseAlsoStopsSubagentsButNotWithContinueFalse() {
        send("UserPromptSubmit", ["prompt": "go"])
        control(["session": "pause"])
        let r = send("PreToolUse", ["tool_name": "Bash", "agent_id": "a1", "tool_input": ["command": "ls"]])
        XCTAssertTrue(denied(r.reply))
        XCTAssertNil(r.reply?["continue"], "continue:false у саб-агента обриває його без звіту головному агенту")
    }

    func testAgentPauseTouchesOnlyThatAgent() {
        send("UserPromptSubmit", ["prompt": "go"])
        control(["agents": ["a1": "pause"]])
        let mine = send("PreToolUse", ["tool_name": "Bash", "agent_id": "a1", "tool_input": ["command": "ls"]])
        XCTAssertTrue(denied(mine.reply))
        XCTAssertEqual(mine.state["paused_agents"] as? [String], ["a1"])
        XCTAssertEqual(mine.state["state"] as? String, "working", "головний агент працює далі")
        XCTAssertNil(send("PreToolUse", ["tool_name": "Bash", "agent_id": "a2", "tool_input": ["command": "ls"]]).reply)
        XCTAssertNil(send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "ls"]]).reply)
        XCTAssertNil(send("PostToolUse", ["tool_name": "Bash", "agent_id": "a1"]).reply, "після кроку саб-агента не втручаємось")
    }

    func testPausedStateHoldsUntilAHumanPrompt() {
        send("UserPromptSubmit", ["prompt": "go"])
        control(["session": "pause", "agents": ["a9": "pause"]])
        send("PostToolUse", ["tool_name": "Bash"])
        XCTAssertEqual(send("SubagentStop").state["state"] as? String, "paused")
        let s = send("UserPromptSubmit", ["prompt": "продовжуй"]).state
        XCTAssertEqual(s["state"] as? String, "working")
        XCTAssertNil(s["paused_at"])
        let c = loadControl("s1")
        XCTAssertNil(c["session"], "промпт людини знімає паузу сесії")
        XCTAssertEqual(c["agents"] as? [String: String], ["a9": "pause"], "паузу саб-агентів не чіпає")
    }

    func testTaskNotificationDoesNotLiftThePause() {
        send("UserPromptSubmit", ["prompt": "go"])
        control(["session": "pause"])
        send("PostToolUse", ["tool_name": "Bash"])
        send("UserPromptSubmit", ["prompt": "<task-notification>\n<task-id>b1</task-id>\n</task-notification>"])
        XCTAssertEqual(loadControl("s1")["session"] as? String, "pause", "сповіщення — не людина: пауза лишається")
        XCTAssertTrue(denied(send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "ls"]]).reply))
    }

    func testTaskThatFinishesBeforeThePauseClearsIt() {
        send("UserPromptSubmit", ["prompt": "go"])
        control(["session": "pause"])
        let s = send("Stop").state
        XCTAssertEqual(s["state"] as? String, "info")
        XCTAssertNil(loadControl("s1")["session"])
    }

    func testOtherVendorsAreNotPaused() {
        vendor = "codex"
        control(["session": "pause"])
        XCTAssertNil(send("PreToolUse", ["tool_name": "shell", "tool_input": ["command": "ls"]]).reply)
    }
}
