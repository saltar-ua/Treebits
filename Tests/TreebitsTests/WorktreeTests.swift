import XCTest
@testable import Treebits

final class WorktreeTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("wt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("webshop/.git/worktrees/feature-login"),
                                                withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func worktree(_ path: String, gitdir: String) throws -> String {
        let dir = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try "gitdir: \(gitdir)\n".write(to: dir.appendingPathComponent(".git"), atomically: true, encoding: .utf8)
        return dir.path
    }

    private func session(_ cwd: String) -> Session {
        Session(id: "s", cwd: cwd, state: .working, updatedAt: Date(), lastPrompt: nil, question: nil,
                pending: 0, pid: 0, tty: nil, termProgram: nil, transcriptPath: nil, title: nil,
                firstPrompt: nil, taskStartedAt: nil, stateSince: nil, taskDuration: nil, contextTokens: 0,
                outputTokens: 0, branch: nil, activity: nil, currentTodo: nil, lastDoneTodo: nil,
                subagentActivity: nil)
    }

    func testWorktreeBesideTheRepoShowsTheRepoName() throws {
        let repo = root.appendingPathComponent("webshop").path
        let cwd = try worktree("feature-login", gitdir: repo + "/.git/worktrees/feature-login")
        XCTAssertEqual(session(cwd).project, "webshop")
        XCTAssertEqual(session(cwd + "/src/api").project, "webshop", "підтека worktree — той самий проєкт")
    }

    func testClaudeAgentWorktreeWithRelativeGitdir() throws {
        let cwd = try worktree("webshop/.claude/worktrees/wt-0001",
                               gitdir: "../../../.git/worktrees/wt-0001")
        XCTAssertEqual(session(cwd).project, "webshop")
    }

    func testPlainRepoAndSubmoduleKeepTheirFolderName() throws {
        XCTAssertEqual(session(root.appendingPathComponent("webshop").path).project, "webshop")
        let sub = try worktree("webshop/vendor/lib", gitdir: "../../.git/modules/lib")
        XCTAssertEqual(session(sub).project, "lib", "підмодуль — окремий проєкт, не worktree")
        XCTAssertEqual(session("/tmp/no-git-here-\(UUID().uuidString)").project.hasPrefix("no-git-here"), true)
    }
}
