// Treebits — Git

import Foundation

/// Git worktree: тека, де `.git` — файл «gitdir: <репозиторій>/.git/worktrees/<назва>».
/// Так працюють `git worktree add` і worktree саб-агентів Claude Code (`.claude/worktrees/agent-…`).
/// Назва проєкту для такої сесії — основний репозиторій, а не тека worktree.
enum GitWorktree {
    private static var cache: [String: String?] = [:]
    private static let lock = NSLock()

    /// Шлях до основного репозиторію, якщо cwd лежить у worktree; інакше nil
    static func mainRepo(_ cwd: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[cwd] { return hit }
        let r = resolve(cwd)
        cache[cwd] = r
        return r
    }

    static func resolve(_ cwd: String) -> String? {
        guard cwd.hasPrefix("/") else { return nil }
        var dir = URL(fileURLWithPath: cwd)
        for _ in 0..<12 {
            let git = dir.appendingPathComponent(".git")
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: git.path, isDirectory: &isDir) {
                // .git — тека: це основна копія репозиторію
                guard !isDir.boolValue, let text = try? String(contentsOf: git, encoding: .utf8),
                      let line = text.split(separator: "\n").first(where: { $0.hasPrefix("gitdir:") }) else { return nil }
                var gitdir = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
                if !gitdir.hasPrefix("/") { gitdir = dir.appendingPathComponent(gitdir).standardized.path }
                guard let r = gitdir.range(of: "/.git/worktrees/") else { return nil }   // підмодуль тощо
                return String(gitdir[..<r.lowerBound])
            }
            let up = dir.deletingLastPathComponent()
            if up.path == dir.path { break }
            dir = up
        }
        return nil
    }
}
