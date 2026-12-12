import XCTest
@testable import Treebits

final class TreeTests: XCTestCase {
    private let now = Date()

    private func session(agents: [SubAgent] = [], bg: [BgTask] = []) -> Session {
        var s = Session(id: "s", cwd: "/p/s", state: .working, updatedAt: now, lastPrompt: nil, question: nil,
                        pending: 0, pid: 0, tty: nil, termProgram: nil, transcriptPath: nil, title: nil,
                        firstPrompt: nil, taskStartedAt: nil, stateSince: nil, taskDuration: nil, contextTokens: 0,
                        outputTokens: 0, branch: nil, activity: nil, currentTodo: nil, lastDoneTodo: nil,
                        subagentActivity: nil)
        s.display = .working
        s.subagents = agents
        s.bg = bg
        return s
    }

    private func agent(_ id: String, running: Bool, bg: [BgTask] = []) -> SubAgent {
        SubAgent(id: id, title: id, type: nil, running: running, activity: nil, startedAt: now, updatedAt: now, bg: bg)
    }

    private func task(_ id: String, end: BgEnd? = nil, line: String? = nil) -> BgTask {
        BgTask(id: id, title: id, command: id, startedAt: now, lastLine: line, end: end)
    }

    private let ok = BgEnd(status: "completed", exitCode: 0, at: Date())
    private let failed = BgEnd(status: "failed", exitCode: 1, at: Date())

    /// «рівень:назва» з позначками: L — останній серед братів, + — від значка йде стовбур вниз, guides як 1/0
    private func describe(_ rows: [TreeRow]) -> [String] {
        rows.map { r in
            let name: String
            switch r.kind {
            case .group(let working, let a, let b, let f, _): name = (working ? "run" : "done") + "[\(a)/\(b)/\(f)]"
            case .agent(let a, _): name = a.id
            case .bg(let t): name = t.id
            case .more(let n): name = "more\(n)"
            }
            return "\(r.level):\(name)" + (r.last ? "L" : "") + (r.openKids ? "+" : "") + r.guides.map { $0 ? "|" : "." }.joined()
        }
    }

    func testRunningAndFinishedSplitIntoGroupsWithTasksUnderTheirAgent() {
        let s = session(agents: [agent("port", running: true, bg: [task("pytest"), task("ruff", end: ok)]),
                                 agent("wire", running: true),
                                 agent("map", running: false)],
                        bg: [task("suite"), task("goldens", end: ok), task("lint", end: failed)])
        // «Готово» за замовчуванням згорнута
        XCTAssertEqual(describe(Tree.rows(s, collapsed: [])), [
            "0:run[2/1/0]L+",
            "1:port+", "2:pytest|", "2:ruffL|",
            "1:wire", "1:suiteL",
            "0:done[1/2/1]L",
        ])
        XCTAssertEqual(describe(Tree.rows(s, collapsed: [Geo.doneKey("s")])).suffix(4), [
            "0:done[1/2/1]L+", "1:map", "1:goldens", "1:lintL",
        ])
    }

    func testLastAgentDoesNotCarryTheTrunkPastItsTasks() {
        let s = session(agents: [agent("a", running: true, bg: [task("t1"), task("t2")])])
        XCTAssertEqual(describe(Tree.rows(s, collapsed: [])), ["0:run[1/0/0]L+", "1:aL+", "2:t1.", "2:t2L."],
                       "у останнього саб-агента стовбур групи не тягнеться повз його процеси")
    }

    func testCollapsingAnAgentHidesItsTasksAndGroupsCanCollapse() {
        let s = session(agents: [agent("a", running: true, bg: [task("t1")])], bg: [task("b")])
        XCTAssertEqual(describe(Tree.rows(s, collapsed: [Geo.bgKey("a")])), ["0:run[1/1/0]L+", "1:a", "1:bL"])
        XCTAssertEqual(describe(Tree.rows(s, collapsed: [Geo.runKey("s")])), ["0:run[1/1/0]L"])
    }

    func testOverflowGetsAMoreRow() {
        let many = (0..<(Geo.maxBgRows + 2)).map { task("t\($0)") }
        let rows = describe(Tree.rows(session(bg: many), collapsed: []))
        XCTAssertEqual(rows.count, 1 + Geo.maxBgRows + 1)
        XCTAssertEqual(rows.last, "1:more2L")
    }

    func testBlockHeightIsTheSumOfRenderedRows() {
        let s = session(agents: [agent("a", running: true, bg: [task("t1", line: "[ 61%]"), task("t2", end: ok)])],
                        bg: [task("b", line: "x")])
        let rows = Tree.rows(s, collapsed: [])
        XCTAssertEqual(Geo.blockHeight(s, collapsed: []),
                       Geo.rowH + Geo.subToggleH + Geo.subRowH + 2 * Geo.bgRowH + 2 * Geo.bgLineH + Geo.bgRowH)
        XCTAssertEqual(Geo.blockHeight(s, collapsed: []), Geo.rowH + rows.reduce(0) { $0 + $1.height })
        XCTAssertEqual(Geo.blockHeight(session(), collapsed: []), Geo.rowH, "без саб-агентів і процесів — лише рядок сесії")
    }

    func testIdleSessionKeepsOnlyWhatStillRuns() {
        var s = session(agents: [agent("done", running: false)], bg: [task("server"), task("old", end: ok)])
        s.display = .idle
        XCTAssertEqual(describe(Tree.rows(s, collapsed: [])).map { String($0.prefix(while: { $0 != "[" })) }, ["0:run", "1:serverL"],
                       "неактивна сесія без дерева «Готово», але працюючий сервер видно")
        s.bg = []
        XCTAssertTrue(Tree.rows(s, collapsed: []).isEmpty)
    }
}
