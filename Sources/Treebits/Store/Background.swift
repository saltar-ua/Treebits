// Treebits — Background: які фонові процеси показувати і чи агент на них чекає

import Foundation

enum Background {
    /// Скільки показувати задачу після завершення, з результатом
    static let keepFinished: TimeInterval = 3 * 60
    /// Довше агент на фонову задачу не чекає: це радше сервер чи watcher, ніж тести
    static let maxWait: TimeInterval = 2 * 3600
    /// Процес із попередньої задачі (агента перебили побічним питанням, а перевірки ще йдуть)
    /// тримає сесію стільки; старший — радше дев-сервер, запущений кілька задач тому
    static let earlierWait: TimeInterval = 30 * 60

    /// Живі задачі (за `alive`) і щойно завершені (з результатом), від найстаріших
    static func visible(_ tasks: [BgTask], ends: [String: BgEnd], now: Date,
                        alive: (BgTask) -> Bool) -> [BgTask] {
        tasks.compactMap { t -> BgTask? in
            var t = t
            if let e = ends[t.id] {
                guard let at = e.at, now.timeIntervalSince(at) < keepFinished else { return nil }
                t.end = e
                return t
            }
            return alive(t) ? t : nil
        }
        .sorted { $0.startedAt < $1.startedAt }
    }

    /// Сесія лишається «В роботі», бо агент чекає свій фоновий процес і продовжить, коли той завершиться.
    /// «В чаті» без питання (просто звіт: «перевірка йде у фоні») теж перебиваємо, а справжнє
    /// питання, готовий план чи помилку — ні: там потрібна людина.
    static func keepsWorking(state: LightState, question: String?, waiting: Bool) -> Bool {
        guard waiting else { return false }
        switch state {
        case .working, .done: return true
        case .info: return question == nil
        case .blocked, .cloud, .idle: return false        // idle від хука — свіжа сесія
        case .paused: return false                         // на паузі з Treebits: не працює, хоч процес і чекає
        }
    }

    /// Агент чекає на свої фонові задачі: є жива й не надто давня. Запущена в поточній задачі тримає
    /// сесію до `maxWait`, у попередній — до `earlierWait` (коли процес завершиться, Claude отримає
    /// сповіщення й продовжить, хоч між тим ти й спитав щось інше). Сервер, запущений давно, не тримає.
    static func awaited(_ tasks: [BgTask], taskStartedAt: Date?, now: Date) -> BgTask? {
        let since = (taskStartedAt ?? .distantPast).addingTimeInterval(-5)
        return tasks.first { t in
            guard t.end == nil else { return false }
            let age = now.timeIntervalSince(t.startedAt)
            return age < (t.startedAt >= since ? maxWait : earlierWait)
        }
    }
}
