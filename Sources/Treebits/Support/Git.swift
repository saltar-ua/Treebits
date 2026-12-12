// Treebits — Git

import Foundation

/// Проєкт сесії за git: назва — це репозиторій, а не тека, в якій працює агент.
/// - worktree (`git worktree add`, `.claude/worktrees/agent-…` саб-агентів Claude Code): основний репозиторій;
/// - окремий клон у теці з назвою гілки: назва з `origin`, якщо вона інша, ніж у теки;
/// - підтека репозиторію: його корінь.
enum GitProject {
    struct Info: Equatable {
        let name: String        // назва проєкту для показу
        let mainRepo: String?   // основний репозиторій, якщо сесія у worktree
    }

    private static var cache: [String: (info: Info?, at: Date)] = [:]
    private static let lock = NSLock()

    /// Знайдене тримаємо, доки застосунок працює: worktree часто видаляють, коли агент закінчив.
    /// «Не git» перевіряємо знову через 30 с: тека могла стати репозиторієм.
    static func info(_ cwd: String) -> Info? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[cwd], hit.info != nil || Date().timeIntervalSince(hit.at) < 30 { return hit.info }
        let r = resolve(cwd)
        cache[cwd] = (r, Date())
        return r
    }

    static func mainRepo(_ cwd: String) -> String? { info(cwd)?.mainRepo }

    static func resolve(_ cwd: String) -> Info? {
        guard cwd.hasPrefix("/") else { return nil }
        // worktree саб-агента Claude Code: проєкт видно зі шляху, навіть коли worktree вже видалили
        for marker in ["/.claude/worktrees/", "/.worktrees/"] {
            if let r = cwd.range(of: marker) {
                let main = String(cwd[..<r.lowerBound])
                return Info(name: name(of: main), mainRepo: main)
            }
        }
        var dir = URL(fileURLWithPath: cwd)
        for _ in 0..<15 {
            let git = dir.appendingPathComponent(".git")
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: git.path, isDirectory: &isDir) {
                if !isDir.boolValue, let main = worktreeMain(git, in: dir) {
                    return Info(name: name(of: main), mainRepo: main)
                }
                return Info(name: name(of: dir.path), mainRepo: nil)    // репозиторій чи підмодуль
            }
            let up = dir.deletingLastPathComponent()
            if up.path == dir.path { break }
            dir = up
        }
        return nil
    }

    /// `.git`-файл worktree: «gitdir: <репозиторій>/.git/worktrees/<назва>» → <репозиторій>
    static func worktreeMain(_ git: URL, in dir: URL) -> String? {
        guard let text = try? String(contentsOf: git, encoding: .utf8),
              let line = text.split(separator: "\n").first(where: { $0.hasPrefix("gitdir:") }) else { return nil }
        var gitdir = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
        if !gitdir.hasPrefix("/") { gitdir = dir.appendingPathComponent(gitdir).standardized.path }
        guard let r = gitdir.range(of: "/.git/worktrees/") else { return nil }      // підмодуль — не worktree
        return String(gitdir[..<r.lowerBound])
    }

    /// Назва репозиторію: тека, а якщо `origin` зветься інакше (клон у теці з назвою гілки) — `origin`
    static func name(of repo: String) -> String {
        let folder = (repo as NSString).lastPathComponent
        guard let origin = originName(repo), origin.lowercased() != folder.lowercased() else { return folder }
        return origin
    }

    /// «git@github.com:org/webshop.git» чи «https://…/webshop» → «webshop»
    static func originName(_ repo: String) -> String? {
        guard let text = try? String(contentsOfFile: repo + "/.git/config", encoding: .utf8) else { return nil }
        var inOrigin = false
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inOrigin = line == "[remote \"origin\"]"; continue }
            guard inOrigin, line.hasPrefix("url") , let eq = line.firstIndex(of: "=") else { continue }
            var url = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            while url.hasSuffix("/") { url.removeLast() }
            if url.hasSuffix(".git") { url.removeLast(4) }
            let last = url.split(whereSeparator: { $0 == "/" || $0 == ":" }).last.map(String.init) ?? ""
            return last.isEmpty ? nil : last
        }
        return nil
    }
}
