import XCTest
@testable import Treebits

final class BackgroundTests: XCTestCase {
    private let now = date("2026-12-10T12:00:00.000Z")

    private func task(_ id: String, startedMinAgo: Double, end: BgEnd? = nil) -> BgTask {
        BgTask(id: id, title: id, command: "cmd \(id)", startedAt: now.addingTimeInterval(-startedMinAgo * 60), end: end)
    }

    // MARK: visible

    func testLiveTasksAreShownOldestFirst() {
        let v = Background.visible([task("b", startedMinAgo: 1), task("a", startedMinAgo: 5)], ends: [:], now: now) { _ in true }
        XCTAssertEqual(v.map(\.id), ["a", "b"])
    }

    func testDeadTaskWithoutEndIsHidden() {
        XCTAssertTrue(Background.visible([task("a", startedMinAgo: 1)], ends: [:], now: now) { _ in false }.isEmpty)
    }

    func testRecentlyFinishedTaskIsShownWithResult() {
        let e = BgEnd(status: "failed", exitCode: 1, at: now.addingTimeInterval(-60))
        let v = Background.visible([task("a", startedMinAgo: 5)], ends: ["a": e], now: now) { _ in true }
        XCTAssertEqual(v.first?.end, e, "кінець важливіший за живий процес з тією ж командою")
    }

    func testFinishedTaskDisappearsAfterKeepTime() {
        let e = BgEnd(status: "completed", exitCode: 0, at: now.addingTimeInterval(-Background.keepFinished - 1))
        XCTAssertTrue(Background.visible([task("a", startedMinAgo: 10)], ends: ["a": e], now: now) { _ in true }.isEmpty)
    }

    func testFinishedTaskWithoutTimeIsHidden() {
        let e = BgEnd(status: "killed", exitCode: nil, at: nil)
        XCTAssertTrue(Background.visible([task("a", startedMinAgo: 1)], ends: ["a": e], now: now) { _ in true }.isEmpty)
    }

    // MARK: awaited — тримає сесію синьою

    func testTaskOfCurrentTaskIsAwaited() {
        let started = now.addingTimeInterval(-10 * 60)
        XCTAssertEqual(Background.awaited([task("a", startedMinAgo: 3)], taskStartedAt: started, now: now)?.id, "a")
    }

    func testTaskFromEarlierTaskIsNotAwaited() {
        // дев-сервер, запущений кілька задач тому
        let started = now.addingTimeInterval(-10 * 60)
        XCTAssertNil(Background.awaited([task("srv", startedMinAgo: 60)], taskStartedAt: started, now: now))
    }

    func testRecentTaskFromEarlierTaskIsAwaited() {
        // перевірки запущено в попередній задачі, потім ти спитав щось побічне — агент їх ще чекає
        let started = now.addingTimeInterval(-1 * 60)
        XCTAssertEqual(Background.awaited([task("checks", startedMinAgo: 9)], taskStartedAt: started, now: now)?.id, "checks")
    }

    func testVeryLongTaskIsNotAwaited() {
        let started = now.addingTimeInterval(-3 * 3600)
        XCTAssertNil(Background.awaited([task("a", startedMinAgo: 150)], taskStartedAt: started, now: now))
    }

    func testFinishedTaskIsNotAwaited() {
        let e = BgEnd(status: "completed", exitCode: 0, at: now)
        XCTAssertNil(Background.awaited([task("a", startedMinAgo: 1, end: e)], taskStartedAt: nil, now: now))
    }
}

final class OutputTailTests: XCTestCase {
    func testLastNonEmptyLine() {
        XCTAssertEqual(lastLine(of: "one\ntwo\n\n  \n"), "two")
    }

    func testAnsiCodesAreRemoved() {
        XCTAssertEqual(lastLine(of: "\u{1B}[32m12 passed\u{1B}[0m in 3.1s\n"), "12 passed in 3.1s")
        XCTAssertEqual(lastLine(of: "\u{1B}]0;title\u{07}ready\n"), "ready")
    }

    func testProgressLineKeepsLastState() {
        XCTAssertEqual(lastLine(of: "Downloading 10%\rDownloading 55%\rDownloading 90%\r"), "Downloading 90%")
    }

    func testEmptyOutput() {
        XCTAssertNil(lastLine(of: ""))
        XCTAssertNil(lastLine(of: "\n\r\n"))
    }

    func testLongLineIsCut() {
        XCTAssertEqual(lastLine(of: String(repeating: "x", count: 500))?.count, 200)
    }

    func testReadsOnlyTheEndOfFile() {
        let f = TempTranscript(["first"] + Array(repeating: String(repeating: "y", count: 100), count: 200) + ["last line"])
        XCTAssertEqual(lastOutputLine(f.path, maxBytes: 64), "last line")
        XCTAssertNil(lastOutputLine("/nonexistent/file.output"))
    }
}

final class TranscriptStateTests: XCTestCase {
    func testApiErrorAsLastMessage() {
        let f = TempTranscript([Fixture.assistantText, Fixture.apiError, Fixture.summaryLine])
        XCTAssertEqual(apiErrorInTranscript(f.path), "API Error: Connection error.")
    }

    func testApiErrorFollowedByPromptIsCleared() {
        XCTAssertNil(apiErrorInTranscript(TempTranscript([Fixture.apiError, Fixture.userPrompt]).path))
    }

    func testSidechainMessagesAreSkipped() {
        let f = TempTranscript([Fixture.apiError, Fixture.sidechainText])
        XCTAssertNotNil(apiErrorInTranscript(f.path), "відповідь саб-агента не знімає помилку основної розмови")
    }

    func testNoApiError() {
        XCTAssertNil(apiErrorInTranscript(TempTranscript([Fixture.userPrompt, Fixture.assistantText]).path))
    }

    func testInterruptionAfterLastHookEvent() {
        let f = TempTranscript([Fixture.assistantText, Fixture.interrupted])
        XCTAssertTrue(interruptedInTranscript(f.path, after: date("2026-12-10T13:04:00.000Z")))
    }

    func testInterruptionBeforeLastHookEventIsIgnored() {
        let f = TempTranscript([Fixture.assistantText, Fixture.interrupted])
        XCTAssertFalse(interruptedInTranscript(f.path, after: date("2026-12-10T13:10:00.000Z")))
    }

    func testOlderInterruptionIsIgnored() {
        let f = TempTranscript([Fixture.interrupted, Fixture.userPrompt, Fixture.assistantText])
        XCTAssertFalse(interruptedInTranscript(f.path, after: .distantPast), "дивимось лише на два останні рядки")
    }
}

final class KeepsWorkingTests: XCTestCase {
    func testWaitingKeepsDoneAndPlainChatReplyWorking() {
        XCTAssertTrue(Background.keepsWorking(state: .done, question: nil, waiting: true))
        XCTAssertTrue(Background.keepsWorking(state: .working, question: nil, waiting: true))
        XCTAssertTrue(Background.keepsWorking(state: .info, question: nil, waiting: true),
                      "звіт у чаті без питання («перевірка йде у фоні») — агент продовжить сам")
    }

    func testQuestionsAndPermissionsStillNeedYou() {
        XCTAssertFalse(Background.keepsWorking(state: .info, question: "Merge now?", waiting: true))
        XCTAssertFalse(Background.keepsWorking(state: .blocked, question: nil, waiting: true))
        XCTAssertFalse(Background.keepsWorking(state: .cloud, question: nil, waiting: true))
        XCTAssertFalse(Background.keepsWorking(state: .idle, question: nil, waiting: true))
    }

    func testNothingAwaited() {
        XCTAssertFalse(Background.keepsWorking(state: .done, question: nil, waiting: false))
    }
}
