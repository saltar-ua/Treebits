import XCTest
@testable import Treebits

final class TabsTests: XCTestCase {
    private func session(_ id: String, _ display: LightState, apiError: String? = nil, vendor: Vendor = .claude) -> Session {
        var s = Session(id: id, cwd: "/p/\(id)", state: display, updatedAt: Date(), lastPrompt: nil, question: nil,
                        pending: 0, pid: 0, tty: nil, termProgram: nil, transcriptPath: nil, title: nil,
                        firstPrompt: nil, taskStartedAt: nil, stateSince: nil, taskDuration: nil, contextTokens: 0,
                        outputTokens: 0, branch: nil, activity: nil, currentTodo: nil, lastDoneTodo: nil,
                        subagentActivity: nil)
        s.display = display
        s.apiError = apiError
        s.vendor = vendor
        return s
    }

    private func ids(_ list: [Session]) -> [String] { list.map { $0.id } }

    override func setUp() {
        UserDefaults.standard.removeObject(forKey: "sessionTab")
    }

    func testSessionsLandInTheirTabs() {
        let list = [session("q", .blocked), session("err", .idle, apiError: "API Error"), session("d", .done),
                    session("w", .working), session("p", .paused), session("i", .idle), session("c", .cloud)]
        XCTAssertEqual(ids(Tabs.sessions(.attention, list)), ["q", "err"], "помилка API — в «Увазі», як у лічильнику")
        XCTAssertEqual(ids(Tabs.sessions(.paused, list)), ["p"])
        XCTAssertEqual(ids(Tabs.sessions(.idle, list)), ["i", "c"], "«Чекає хмару» — серед неактивних")
    }

    func testAttentionTabOnlyWhenItHasSessions() {
        XCTAssertEqual(Tabs.shown([session("w", .working)]), [.working, .done, .paused, .idle])
        XCTAssertEqual(Tabs.shown([session("w", .working), session("q", .info)]), [.attention, .working, .done, .paused, .idle])
    }

    func testEmptyTabFallsBackToFirstNonEmpty() {
        let list = [session("d", .done), session("i", .idle)]
        XCTAssertEqual(Tabs.effective(.idle, list), .idle)
        XCTAssertEqual(Tabs.effective(.working, list), .done)
        XCTAssertEqual(Tabs.effective(.paused, []), .paused, "без сесій вкладка не змінюється")
    }

    func testVisibleShowsCurrentTabOfCurrentVendor() {
        let ui = UIState()
        ui.tab = .working
        let list = [session("w", .working), session("x", .working, vendor: .codex), session("d", .done)]
        XCTAssertEqual(ids(ui.visible(list)), ["w"])
        ui.vendor = .codex
        XCTAssertEqual(ids(ui.visible(list)), ["x"])
    }

    func testNewAttentionSessionOpensAttentionOnce() {
        let ui = UIState()
        ui.tab = .working
        let calm = [session("w", .working), session("d", .done)]
        ui.sync(calm)
        XCTAssertEqual(ui.tab, .working)
        let asked = calm + [session("q", .blocked)]
        ui.sync(asked)
        XCTAssertEqual(ui.tab, .attention)
        ui.tab = .done
        ui.sync(asked)
        XCTAssertEqual(ui.tab, .done, "та сама сесія вкладку вдруге не перемикає")
        ui.sync(asked + [session("q2", .blocked, vendor: .codex)])
        XCTAssertEqual(ui.tab, .done, "сесія іншого агента вкладку не перемикає")
    }

    func testEmptiedTabSwitchesToFirstNonEmpty() {
        let ui = UIState()
        ui.sync([session("w", .working)])
        ui.tab = .working
        ui.sync([session("w", .done)])
        XCTAssertEqual(ui.tab, .done)
    }

    func testGreyCounterOpensPausedWhenNothingIsIdle() {
        let ui = UIState()
        let list = [session("w", .working), session("p", .paused)]
        ui.tapCounter(.idle, vendor: .claude, sessions: list)
        XCTAssertEqual(ui.tab, .paused)
        XCTAssertTrue(ui.expanded)
        ui.tapCounter(.idle, vendor: .claude, sessions: list)
        XCTAssertFalse(ui.expanded, "повторний клік згортає панель")
    }

    func testPanelHeightIsTheTabsSessions() {
        let two = [session("a", .working), session("b", .working)]
        XCTAssertEqual(Geo.panel(two, collapsed: []).height,
                       Geo.headerH + 1 + Geo.tabBarH + 8 + 2 * Geo.rowH + Geo.rowGap)
    }

    func testPanelHeightStopsAtMaxRows() {
        let many = (0..<(Geo.maxRows + 3)).map { session("w\($0)", .working) }
        XCTAssertEqual(Geo.panel(many, collapsed: []).height, Geo.panel(Array(many.prefix(Geo.maxRows)), collapsed: []).height,
                       "сесії за межею гортаються, висоту не додають")
    }

    func testLiveCountsIncludeSubagentTasks() {
        let now = Date()
        var w = session("w", .working)
        w.subagents = [SubAgent(id: "a", title: "a", type: nil, running: true, activity: nil, startedAt: now, updatedAt: now,
                                bg: [BgTask(id: "t1", title: "t1", command: "t1", startedAt: now, lastLine: nil, end: nil)]),
                       SubAgent(id: "b", title: "b", type: nil, running: false, activity: nil, startedAt: now, updatedAt: now, bg: [])]
        w.bg = [BgTask(id: "t2", title: "t2", command: "t2", startedAt: now, lastLine: nil, end: nil),
                BgTask(id: "t3", title: "t3", command: "t3", startedAt: now, lastLine: nil, end: BgEnd(status: "completed", exitCode: 0, at: now))]
        let live = LiveCounts([w, session("d", .done)])
        XCTAssertEqual([live.sessions, live.agents, live.bg], [1, 1, 2], "завершені саб-агенти й процеси не рахуються")
    }

    func testSecondsAgoForLiveSignals() {
        XCTAssertTrue(formatSince(Date().addingTimeInterval(-4)).hasPrefix("4"))
        XCTAssertEqual(formatSince(Date().addingTimeInterval(-600)), formatAgo(Date().addingTimeInterval(-600)))
    }
}
