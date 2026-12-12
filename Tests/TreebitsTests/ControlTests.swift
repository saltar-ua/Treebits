import XCTest
@testable import Treebits

final class ControlTests: XCTestCase {
    func testControlStateFromFiles() {
        XCTAssertEqual(sessionControl([:], hookState: .working), SessionControl.none)
        XCTAssertEqual(sessionControl(["session": "pause"], hookState: .working), .pausing, "пауза запитана, агент ще доробляє крок")
        XCTAssertEqual(sessionControl(["session": "pause"], hookState: .paused), .paused, "хук побачив паузу й зупинив агента")
        XCTAssertEqual(sessionControl([:], hookState: .paused), .paused, "агент зупинився, а файл керування вже прибрали")
        XCTAssertEqual(sessionControl(["session": "stop", "stopped_at": 100.0], hookState: .paused),
                       .stopped(Date(timeIntervalSince1970: 100)), "стоп важить більше за паузу")
    }

    func testAgentIdComesFromTheTranscriptName() {
        func a(_ id: String) -> SubAgent { SubAgent(id: id, title: "t", type: nil, running: true, activity: nil, startedAt: Date(), updatedAt: Date()) }
        XCTAssertEqual(a("/p/s/subagents/agent-a0000000000000001.jsonl").agentId, "a0000000000000001")
        XCTAssertNil(a("toolu_01ABC").agentId, "ще без транскрипту — керувати нема чим")
        XCTAssertNil(a("/p/s/subagents/other.jsonl").agentId)
    }

    func testPausedAgentStaysInWorkingGroup() {
        var s = Session(id: "s", cwd: "/p/s", state: .working, updatedAt: Date(), lastPrompt: nil, question: nil,
                        pending: 0, pid: 1, tty: nil, termProgram: nil, transcriptPath: nil, title: nil,
                        firstPrompt: nil, taskStartedAt: nil, stateSince: nil, taskDuration: nil, contextTokens: 0,
                        outputTokens: 0, branch: nil, activity: nil, currentTodo: nil, lastDoneTodo: nil, subagentActivity: nil)
        s.subagents = [SubAgent(id: "/p/agent-x1.jsonl", title: "x", type: nil, running: false, activity: nil, startedAt: Date(), updatedAt: Date())]
        s.pausedAgents = ["x1"]
        let rows = Tree.rows(s, collapsed: [])
        guard case .group(let working, let agents, _, _, _) = rows.first?.kind else { return XCTFail() }
        XCTAssertTrue(working, "саб-агент на паузі не завершив задачу — він не в «Готово»")
        XCTAssertEqual(agents, 1)
    }
}
