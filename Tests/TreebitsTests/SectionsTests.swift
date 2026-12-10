import XCTest
@testable import Treebits

final class SectionsTests: XCTestCase {
    private func session(_ id: String, _ display: LightState, apiError: String? = nil) -> Session {
        var s = Session(id: id, cwd: "/p/\(id)", state: display, updatedAt: Date(), lastPrompt: nil, question: nil,
                        pending: 0, pid: 0, tty: nil, termProgram: nil, transcriptPath: nil, title: nil,
                        firstPrompt: nil, taskStartedAt: nil, stateSince: nil, taskDuration: nil, contextTokens: 0,
                        outputTokens: 0, branch: nil, activity: nil, currentTodo: nil, lastDoneTodo: nil,
                        subagentActivity: nil)
        s.display = display
        s.apiError = apiError
        return s
    }

    private func describe(_ items: [Geo.ListItem]) -> [String] {
        items.map {
            switch $0 {
            case .section(let g, let list): return "#\(g.rawValue):\(list.count)"
            case .session(let s): return s.id
            }
        }
    }

    func testSessionsAreGroupedInCounterOrder() {
        let list = [session("q", .blocked), session("d", .done), session("w1", .working),
                    session("w2", .working), session("i", .idle), session("err", .idle, apiError: "API Error")]
        XCTAssertEqual(describe(Geo.listItems(list)),
                       ["#attention:2", "q", "err", "#done:1", "d", "#working:2", "w1", "w2", "#idle:1", "i"],
                       "сесія з помилкою API — у «Потребує уваги», як у лічильнику")
    }

    func testCloudSessionsAreWithIdle() {
        XCTAssertEqual(describe(Geo.listItems([session("w", .working), session("c", .cloud)])),
                       ["#working:1", "w", "#idle:1", "c"])
    }

    func testNoHeadersForASingleGroup() {
        XCTAssertEqual(describe(Geo.listItems([session("a", .working), session("b", .working)])), ["a", "b"])
        XCTAssertTrue(Geo.listItems([]).isEmpty)
    }

    func testPanelHeightCountsSectionHeaders() {
        let one = [session("a", .working), session("b", .working)]
        let two = [session("a", .working), session("b", .idle)]
        let flat = Geo.panel(one, collapsed: []).height
        XCTAssertEqual(Geo.panel(two, collapsed: []).height, flat + 2 * (Geo.sectionH + Geo.rowGap))
    }

    func testPanelHeightStopsAtMaxRows() {
        let many = (0..<(Geo.maxRows + 3)).map { session("w\($0)", .working) } + [session("i", .idle)]
        let exact = Array(many.prefix(Geo.maxRows)) + [session("i", .idle)]
        XCTAssertEqual(Geo.panel(many, collapsed: []).height, Geo.panel(Array(exact.prefix(Geo.maxRows)), collapsed: []).height
                       + Geo.sectionH + Geo.rowGap, "розділ «Неактивні» за межею — гортається, висоту не додає")
    }
}
