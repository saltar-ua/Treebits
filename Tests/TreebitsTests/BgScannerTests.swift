import XCTest
@testable import Treebits

final class BgScannerTests: XCTestCase {
    private func scan(_ lines: [String]) -> (tasks: [String: BgTask], ends: [String: BgEnd]) {
        let f = TempTranscript(lines)
        let r = BgScanner().scan(f.path)
        return (Dictionary(uniqueKeysWithValues: r.tasks.map { ($0.id, $0) }), r.ends)
    }

    // MARK: запуск

    func testExplicitBackgroundInMainTranscript() {
        let t = scan([Fixture.launchExplicit, Fixture.resultExplicit]).tasks["bAAA"]
        XCTAssertEqual(t?.title, "Run tests")
        XCTAssertEqual(t?.command, "pytest -q\nexit 0")
        XCTAssertEqual(t?.outputPath, "\(Fixture.out)/bAAA.output")
        XCTAssertEqual(t?.startedAt, date("2026-12-10T10:00:00.000Z"), "час запуску — з tool_use, а не з результату")
    }

    func testAutoMovedToBackgroundInMainTranscript() {
        let t = scan([Fixture.launchMoved, Fixture.resultMoved]).tasks["bBBB"]
        XCTAssertEqual(t?.title, "make build && make test", "без description назва — перший рядок команди")
        XCTAssertEqual(t?.command, "make build && make test", "команда потрібна, щоб знайти живий процес")
        XCTAssertEqual(t?.outputPath, "\(Fixture.out)/bBBB.output")
    }

    func testPlainBashMentioningPhraseIsNotATask() {
        XCTAssertTrue(scan([Fixture.launchPlain, Fixture.resultPlain]).tasks.isEmpty,
                      "у головному транскрипті ID береться лише з toolUseResult")
    }

    func testExplicitBackgroundInSubagentTranscript() {
        let t = scan([Fixture.subLaunchExplicit, Fixture.subResultExplicit]).tasks["bS11"]
        XCTAssertEqual(t?.title, "E2E suite")
        XCTAssertEqual(t?.outputPath, "\(Fixture.out)/bS11.output")
    }

    func testAutoMovedInSubagentTranscriptWithTextBlocks() {
        let t = scan([Fixture.subLaunchMoved, Fixture.subResultMoved]).tasks["bS22"]
        XCTAssertEqual(t?.command, "until grep -q done /tmp/x.log; do sleep 10; done")
        XCTAssertEqual(t?.outputPath, "\(Fixture.out)/bS22.output", "шлях — з повідомлення про фон, а не з виводу команди")
    }

    func testNonBashResultIsNotATask() {
        XCTAssertTrue(scan([Fixture.subLaunchRead, Fixture.subResultRead]).tasks.isEmpty)
    }

    func testResultWithoutKnownLaunchInSubagentIsIgnored() {
        XCTAssertTrue(scan([Fixture.subResultExplicit]).tasks.isEmpty)
    }

    func testOldLaunchesAreForgotten() {
        // 64 інших Bash між запуском і результатом: запуск забуто, задачі в саб-агенті немає
        let others = (0..<70).map {
            #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_n\#($0)","name":"Bash","input":{"command":"true"}}]}}"#
        }
        XCTAssertTrue(scan([Fixture.subLaunchExplicit] + others + [Fixture.subResultExplicit]).tasks.isEmpty)
    }

    // MARK: завершення

    func testCompletedNotification() {
        let e = scan([Fixture.notification("bAAA", status: "completed", exit: 0, at: "2026-12-10T10:05:00.000Z")]).ends["bAAA"]
        XCTAssertEqual(e, BgEnd(status: "completed", exitCode: 0, at: date("2026-12-10T10:05:00.000Z")))
        XCTAssertEqual(e?.ok, true)
    }

    func testCompletedWithNonZeroExitIsNotOk() {
        let e = scan([Fixture.notification("bAAA", status: "completed", exit: 1, at: "2026-12-10T10:05:00.000Z")]).ends["bAAA"]
        XCTAssertEqual(e?.exitCode, 1)
        XCTAssertEqual(e?.ok, false)
    }

    func testEachNotificationKeepsItsOwnStatus() {
        let ends = scan([Fixture.twoNotifications]).ends
        XCTAssertEqual(ends["bONE"]?.status, "completed")
        XCTAssertEqual(ends["bONE"]?.exitCode, 0)
        XCTAssertEqual(ends["bTWO"]?.status, "failed")
        XCTAssertEqual(ends["bTWO"]?.exitCode, 2)
        XCTAssertEqual(ends["bTWO"]?.ok, false)
    }

    func testNonTerminalStatusDoesNotEndTask() {
        XCTAssertNil(scan([Fixture.runningNotification]).ends["bAAA"])
    }

    func testFirstEndWins() {
        let ends = scan([
            Fixture.notification("bAAA", status: "completed", exit: 0, at: "2026-12-10T10:05:00.000Z"),
            Fixture.notification("bAAA", status: "completed", exit: 0, at: "2026-12-10T10:06:00.000Z"),
        ]).ends
        XCTAssertEqual(ends["bAAA"]?.at, date("2026-12-10T10:05:00.000Z"), "enqueue і повтор у повідомленні — один кінець")
    }

    func testTaskStopAndKillShell() {
        let ends = scan([Fixture.taskStop, Fixture.killShell]).ends
        XCTAssertEqual(ends["bBBB"]?.status, "killed")
        XCTAssertEqual(ends["bS11"]?.status, "killed")
        XCTAssertEqual(ends["bS11"]?.at, date("2026-12-10T12:03:00.000Z"))
    }

    // MARK: інкрементальне читання

    func testIncrementalScanAndPartialLine() {
        let f = TempTranscript([Fixture.launchMoved])
        let scanner = BgScanner()
        XCTAssertTrue(scanner.scan(f.path).tasks.isEmpty)

        f.append([Fixture.resultMoved], newline: false)          // рядок ще дописується
        XCTAssertTrue(scanner.scan(f.path).tasks.isEmpty, "незавершений рядок не читаємо")

        f.append([""])                                             // тепер рядок закінчено
        XCTAssertEqual(scanner.scan(f.path).tasks.map(\.id), ["bBBB"])

        f.append([Fixture.notification("bBBB", status: "completed", exit: 0, at: "2026-12-10T10:09:00.000Z")])
        XCTAssertEqual(scanner.scan(f.path).ends["bBBB"]?.ok, true, "запуск пам'ятається між порціями")
    }

    func testRewrittenFileIsReadAgain() {
        let f = TempTranscript([Fixture.launchExplicit, Fixture.resultExplicit])
        let scanner = BgScanner()
        XCTAssertEqual(scanner.scan(f.path).tasks.count, 1)
        try? Data().write(to: URL(fileURLWithPath: f.path))      // файл переписано коротшим
        f.append([Fixture.subLaunchExplicit, Fixture.subResultExplicit])
        XCTAssertEqual(scanner.scan(f.path).tasks.map(\.id), ["bS11"])
    }
}
