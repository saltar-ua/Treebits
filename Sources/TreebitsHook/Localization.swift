// TreebitsHook — мова текстів, які хук пише у файли сесій (її задає застосунок у ~/.claude/treebits/lang)

import Foundation

enum Lang {
    static let code: String = {
        if let s = try? String(contentsOf: baseDir.appendingPathComponent("lang"), encoding: .utf8) {
            let c = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if c == "uk" || c == "en" { return c }
        }
        for l in Locale.preferredLanguages {
            if l.hasPrefix("uk") { return "uk" }
            if l.hasPrefix("en") { return "en" }
        }
        return "en"
    }()
}

/// Перекладає рядок інтерфейсу. Ключ — український текст; %@ замінюються аргументами по черзі.
func L(_ key: String, _ args: String...) -> String {
    var s = Lang.code == "uk" ? key : (english[key] ?? key)
    for a in args {
        guard let r = s.range(of: "%@") else { break }
        s.replaceSubrange(r, with: a)
    }
    return s
}

private let english: [String: String] = [
    "Claude ставить тобі питання": "Claude is asking you a question",
    "Виконує: ": "Running: ",
    "Думає…": "Thinking…",
    "Зупинився з помилкою": "Stopped with an error",
    "Не вдалося прочитати %@ (невалідний JSON) — нічого не змінено.\n": "Couldn't read %@ (invalid JSON) — nothing changed.\n",
    "Пише %@": "Writing %@",
    "План готовий — переглянь і підтверди": "The plan is ready — review and approve",
    "Планує задачі": "Planning tasks",
    "Поставлено на паузу в Treebits": "Paused in Treebits",
    "Потрібен дозвіл: ": "Permission needed: ",
    "Потрібен твій дозвіл": "Your permission is needed",
    "Прибрано %@ (лишався порожнім)": "Removed %@ (it was left empty)",
    "Редагує %@": "Editing %@",
    "Саб-агент: ": "Subagent: ",
    "Хуки Treebits прибрано з %@": "Treebits hooks removed from %@",
    "Читає %@": "Reading %@",
    "Шукає «%@»": "Searching “%@”",
    "Шукає в інтернеті: %@": "Searching the web: %@",
    "Шукає файли %@": "Finding files %@",
    "сторінку": "a page",
    "файли": "files",
    "інструмент": "a tool",
]
