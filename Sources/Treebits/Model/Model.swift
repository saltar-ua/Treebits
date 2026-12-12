// Treebits — Model

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

let sessionsDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".claude/treebits/sessions")

enum LightState: String {
    case idle, working, done, blocked, info, cloud, paused

    var color: Color {
        switch self {
        case .cloud: return Color(red: 0.66, green: 0.55, blue: 1.00)
        case .paused: return Color(red: 0.62, green: 0.71, blue: 0.84)
        case .working: return Color(red: 0.22, green: 0.55, blue: 1.00)
        case .done: return Color(red: 0.20, green: 0.84, blue: 0.35)
        case .blocked: return Color(red: 0.97, green: 0.26, blue: 0.22)
        case .info: return Color(red: 1.00, green: 0.80, blue: 0.10)
        case .idle: return Color(white: 0.78)
        }
    }
    var nsColor: NSColor { NSColor(color) }
    var title: String {
        switch self {
        case .working: return L("В роботі")
        case .done: return L("Готово")
        case .blocked: return L("Питання")
        case .info: return L("В чаті")
        case .idle: return L("Неактивна")
        case .cloud: return L("Чекає хмару")
        case .paused: return L("На паузі")
        }
    }
    var rank: Int {
        switch self {
        case .blocked: return 4
        case .info: return 3
        case .done: return 2
        case .working: return 1
        case .cloud: return 0
        case .paused: return 0
        case .idle: return 0
        }
    }
}

struct SubAgent: Identifiable, Equatable {
    let id: String
    let title: String
    let type: String?
    var model: String? = nil
    let running: Bool
    let activity: String?
    let startedAt: Date
    let updatedAt: Date
    var bg: [BgTask] = []          // фонові процеси, запущені цим саб-агентом
    var lastAt: Date? = nil        // останній запис у транскрипті
    var tokens: Int = 0            // розмір контексту на останньому кроці (як у Claude Code)

    /// agent_id з хуків Claude Code: id — шлях до транскрипту …/agent-<agent_id>.jsonl
    var agentId: String? {
        guard id.hasSuffix(".jsonl") else { return nil }
        let name = (id as NSString).lastPathComponent
        guard name.hasPrefix("agent-") else { return nil }
        return String(name.dropFirst(6).dropLast(6))
    }
}

/// Керування сесією з Treebits
enum SessionControl: Equatable {
    case none
    case pausing                   // пауза запитана: агент доробляє поточний крок
    case paused                    // зупинився після кроку; «Продовжити» надішле «продовжуй»
    case stopped(Date)             // процеси заморожено сигналом; «Продовжити» їх розморозить
}

/// Фоновий процес Bash: ще працює або щойно завершився
struct BgTask: Identifiable, Equatable {
    let id: String                 // backgroundTaskId
    let title: String
    let command: String
    let startedAt: Date
    var outputPath: String? = nil  // файл, куди Claude Code пише вивід
    var lastLine: String? = nil    // останній непорожній рядок виводу
    var end: BgEnd? = nil          // nil — ще працює
}

/// Чим завершився фоновий процес (з <task-notification> або виклику TaskStop)
struct BgEnd: Equatable {
    let status: String             // completed / failed / killed / stopped / …
    let exitCode: Int?
    let at: Date?
    var ok: Bool { status == "completed" && (exitCode ?? 0) == 0 }
}

/// Який агент веде сесію. Порядок — порядок корпусів у стовпчику.
enum Vendor: String, CaseIterable, Identifiable {
    case claude, codex, cursor, gemini, grok
    var id: String { rawValue }
    var name: String { rawValue.uppercased() }
    var title: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .cursor: return "Cursor"
        case .gemini: return "Gemini"
        case .grok: return "Grok"
        }
    }
    /// CLI: один процес — одна сесія (Cursor тримає всі розмови в одному процесі)
    var oneSessionPerProcess: Bool { self == .claude || self == .codex || self == .gemini }
}

struct Session: Identifiable, Equatable {
    let id: String
    let cwd: String
    let state: LightState
    let updatedAt: Date
    let lastPrompt: String?
    let question: String?
    let pending: Int
    let pid: Int32
    let tty: String?
    let termProgram: String?
    let transcriptPath: String?
    let title: String?
    let firstPrompt: String?
    let taskStartedAt: Date?
    let stateSince: Date?
    let taskDuration: TimeInterval?
    let contextTokens: Int
    let outputTokens: Int
    let branch: String?
    let activity: String?
    let currentTodo: String?
    let lastDoneTodo: String?
    let subagentActivity: Date?
    var subagents: [SubAgent] = []
    var bg: [BgTask] = []          // фонові процеси головного агента
    var awaitedBg: BgTask?         // фоновий процес поточної задачі, на який чекає агент
    var waitingBg: Bool { awaitedBg != nil }
    var contextPct: Int = 0        // заповненість контекстного вікна, %
    var apiError: String?          // сесія зупинилась через помилку API (мережа тощо)
    var model: String?
    var display: LightState = .idle
    var remote = false             // керується хмарною розмовою (Remote Control)
    var awaitingCloud = false      // останній звіт у хмару закінчився питанням до людини
    var stalled = false            // «в роботі», але давно без жодних ознак життя
    var vendor: Vendor = .claude
    var control: SessionControl = .none
    var pausedAgents: Set<String> = []     // agent_id саб-агентів, яким запитали паузу
    var agentsStopped: Set<String> = []    // … і ті, що вже зупинились на паузу (за хуком)
    var pausedAt: Date?
    /// Пауза й стоп є лише для Claude Code: для нього є хуки й відомий процес CLI
    var controllable: Bool { vendor == .claude && pid > 0 }

    /// Назва проєкту; для git worktree — назва основного репозиторію (гілка — у рядку метаданих)
    var project: String {
        if let repo = GitWorktree.mainRepo(cwd) { return (repo as NSString).lastPathComponent }
        let name = (cwd as NSString).lastPathComponent
        return name.isEmpty ? vendor.rawValue : name
    }
    /// Для сповіщень: «Codex · проєкт», для Claude — просто проєкт
    var label: String { vendor == .claude ? project : "\(vendor.title) · \(project)" }
}

enum SessionGroup: String, CaseIterable {
    case attention, done, working, paused, idle      // порядок — порядок розділів у списку
    var title: String {
        switch self {
        case .attention: return L("Потребує уваги")
        case .done: return L("Готово")
        case .working: return L("В роботі")
        case .paused: return L("На паузі")
        case .idle: return L("Неактивні")
        }
    }
    /// Коротка назва для вкладки панелі
    var tabTitle: String { self == .attention ? L("Увага") : title }
}

/// Що зараз працює: сесії, саб-агенти, фонові процеси (для чипів на корпусі й у заголовку панелі)
struct LiveCounts: Equatable {
    var sessions = 0, agents = 0, bg = 0
    init(_ list: [Session]) {
        for s in list {
            if sessionGroup(s) == .working { sessions += 1 }
            agents += s.subagents.filter { $0.running }.count
            bg += s.bg.filter { $0.end == nil }.count + s.subagents.reduce(0) { $0 + $1.bg.filter { $0.end == nil }.count }
        }
    }
}

/// Вкладки панелі сесій: «Увага» (лише коли в ній щось є), «В роботі», «Готово», «На паузі», «Неактивні»
enum Tabs {
    static let order: [SessionGroup] = [.attention, .working, .done, .paused, .idle]

    static func sessions(_ g: SessionGroup, _ list: [Session]) -> [Session] { list.filter { sessionGroup($0) == g } }

    static func shown(_ list: [Session]) -> [SessionGroup] {
        order.filter { $0 != .attention || list.contains { sessionGroup($0) == .attention } }
    }

    /// Вибрана вкладка, а якщо вона порожня — перша непорожня
    static func effective(_ want: SessionGroup, _ list: [Session]) -> SessionGroup {
        if list.contains(where: { sessionGroup($0) == want }) { return want }
        return order.first { g in list.contains { sessionGroup($0) == g } } ?? want
    }
}

func sessionGroup(_ s: Session) -> SessionGroup {
    if s.display == .blocked || s.display == .info || s.apiError != nil { return .attention }
    switch s.display {
    case .done: return .done
    case .working: return .working
    case .paused: return .paused
    default: return .idle
    }
}
