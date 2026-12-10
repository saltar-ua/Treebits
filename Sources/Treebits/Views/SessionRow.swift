// Treebits — SessionRow

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

private let hhmm: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f
}()

struct SessionRow: View {
    let session: Session
    @ObservedObject var store: Store
    @State private var hover = false

    /// «Асгард»: руна для стану сесії
    var stateRune: String {
        if session.apiError != nil { return "ᚺ" }
        switch session.display {
        case .working: return "ᚱ"
        case .blocked: return "ᚾ"
        case .done: return "ᛏ"
        case .info: return "ᚨ"
        case .cloud: return "ᛚ"
        case .idle: return "ᛁ"
        }
    }

    var statusColor: Color { session.apiError != nil ? T.orange : session.display.boardColor }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if Theme.current.asgard {                    // руна стану
                Text(stateRune).font(.system(size: 13, weight: .semibold)).foregroundColor(statusColor)
                    .shadow(color: statusColor.opacity(0.7), radius: 3).frame(width: 12)
            }
            Text(hhmm.string(from: session.stateSince ?? session.updatedAt))
                .font(mono(12, .medium))
                .foregroundColor(Theme.current.kind == .native ? T.muted : T.accent2)
                .frame(width: Theme.current.asgard ? 38 : 42, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    GlitchText(text: Theme.current.upper ? session.project.uppercased() : session.project,
                               font: mono(12, .bold), color: T.text, active: session.display == .blocked)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if let n = name {
                        Text(n)
                            .font(mono(10.5))
                            .foregroundColor(T.muted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 6)
                    if hover {
                        HStack(spacing: 4) {
                            quickButton(up(L("Відкрити")), help: L("Перейти в термінал сесії")) { store.open(session) }
                            quickButton(up(L("Папка")), help: L("Відкрити папку проєкту у Finder")) {
                                NSWorkspace.shared.open(URL(fileURLWithPath: session.cwd))
                            }
                        }
                        .transition(.opacity)
                    } else {
                        TimelineView(.periodic(from: .now, by: 20)) { _ in
                            Text(up(statusLabel))
                                .font(mono(10.5, .bold))
                                .foregroundColor(statusColor)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, Theme.current.kind == .native ? 7 : 0)
                                .padding(.vertical, Theme.current.kind == .native ? 1.5 : 0)
                                .background(Capsule().fill(Theme.current.kind == .native ? statusColor.opacity(0.16) : .clear))
                                .animation(.easeInOut(duration: 0.25), value: session.display)
                        }
                        .transition(.opacity)
                    }
                }
                TypingText(text: detail, font: mono(11), color: T.dim)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !meta.isEmpty || session.contextPct >= 80 {
                    HStack(spacing: 6) {
                        if session.contextPct >= 80 {
                            Text(up(L("Контекст %@%", "\(session.contextPct)")))
                                .font(mono(9.5, .bold))
                                .foregroundColor(.black)
                                .padding(.horizontal, 3)
                                .background(T.orange)
                                .fixedSize()
                                .help(L("Контекст майже заповнений — зроби /compact"))
                        }
                        Text(meta)
                            .font(mono(9.5))
                            .foregroundColor(T.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Geo.rowH, maxHeight: Geo.rowH, alignment: .topLeading)
        .overlay(alignment: .bottomTrailing) {
            if session.apiError != nil {
                Button { store.restore(session) } label: {
                    Image(systemName: store.restoring.contains(session.id) ? "hourglass" : "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 22, height: 22)
                        .background(T.orange)
                }
                .buttonStyle(.plain)
                .padding(6)
                .help(L("Відновити: ввести «%@» у цю сесію", "\(Restorer.message)"))
            }
        }
        .background(FlapBackground(hover: hover, state: statusColor))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeInOut(duration: 0.15)) { hover = h } }
        .onTapGesture { store.open(session) }
        .help(L("%@\nТермінал: %@ · %@ · pid %@", "\(session.cwd)", "\(session.termProgram ?? L("невідомо"))", "\(session.tty ?? L("без tty"))", "\(session.pid)"))
        .contextMenu {
            Button(L("Перейти в термінал")) { store.open(session) }
            Button(L("Позначити як неактивну")) { store.acknowledge(session) }
            Divider()
            Button(L("Відкрити папку проєкту")) {
                NSWorkspace.shared.open(URL(fileURLWithPath: session.cwd))
            }
            Button(L("Скопіювати шлях")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(session.cwd, forType: .string)
            }
        }
    }

    func quickButton(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(mono(9.5, .bold))
                .foregroundColor(T.amber)
                .padding(.horizontal, 5)
                .frame(height: 16)
                .overlay(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 4 : 0).stroke(T.amber, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    /// Назва сесії: /rename або summary від Claude Code, інакше перший промпт
    var name: String? {
        let raw = session.title ?? session.firstPrompt
        if let r = raw, r.hasPrefix("<") { return nil }
        let n = raw?
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return (n?.isEmpty ?? true) ? nil : n
    }

    var statusLabel: String {
        let now = Date()
        if store.restoring.contains(session.id) { return L("Відновлюю…") }
        if store.restoreFailed.contains(session.id) { return L("Не вдалося відновити") }
        if session.apiError != nil { return L("Помилка API · %@", "\(formatAgo(session.updatedAt))") }
        switch session.display {
        case .working:
            let start = session.taskStartedAt ?? session.stateSince ?? session.updatedAt
            return L("В роботі %@", "\(formatDuration(now.timeIntervalSince(start)))")
        case .blocked:
            return L("Чекає %@", "\(formatDuration(now.timeIntervalSince(session.stateSince ?? session.updatedAt)))")
        case .info:
            return L("В чаті · %@", "\(formatDuration(now.timeIntervalSince(session.stateSince ?? session.updatedAt)))")
        case .done:
            return L("Готово · %@", "\(formatDuration(now.timeIntervalSince(session.stateSince ?? session.updatedAt)))")
        case .idle:
            return session.stalled ? L("Можливо, зависла") : L("Неактивна")
        case .cloud:
            return L("Чекає хмару · %@", "\(formatDuration(now.timeIntervalSince(session.stateSince ?? session.updatedAt)))")
        }
    }

    var meta: String {
        var parts: [String] = []
        if let m = session.model { parts.append(m) }
        if let b = session.branch { parts.append("⎇ \(b)") }
        if session.contextTokens > 0 { parts.append(L("контекст %@", "\(formatTokens(session.contextTokens))")) }
        if session.outputTokens > 0 { parts.append(L("вивід %@", "\(formatTokens(session.outputTokens))")) }
        if session.display == .done, let d = session.taskDuration { parts.append(L("за %@", "\(formatDuration(d))")) }
        return parts.joined(separator: " · ")
    }

    /// Короткий текст: що саме зараз відбувається
    var detail: String {
        if let err = session.apiError { return err }
        switch session.display {
        case .blocked:
            return session.question ?? L("Чекає на твоє рішення")
        case .info:
            return session.question ?? L("Відповів у чаті")
        case .working:
            // агент уже зупинився і чекає результату фонового процесу
            if let t = session.awaitedBg, session.state != .working {
                return L("Чекає фоновий процес: %@", t.title.replacingOccurrences(of: "\n", with: " "))
            }
            let now = session.currentTodo ?? session.activity
            var agents: String?
            let running = max(session.subagents.filter { $0.running }.count, session.pending)
            if running > 0 {
                agents = running == 1 ? L("саб-агент працює") : L("саб-агентів працює: %@", "\(running)")
            }
            return [now, agents].compactMap { $0 }.joined(separator: " · ").ifEmpty(L("Думає…"))
        case .done:
            return session.lastDoneTodo.map { L("Зроблено: %@", "\($0)") } ?? L("Задачу виконано")
        case .idle:
            if session.stalled {
                return L("Жодних подій %@, процес не навантажений", "\(formatDuration(Date().timeIntervalSince(session.updatedAt)))")
            }
            return session.lastDoneTodo.map { L("Останнє: %@", "\($0)") } ?? L("Чекає на задачу")
        case .cloud:
            return session.question ?? L("Спитала тебе через хмарну розмову, чекає відповіді")
        }
    }
}

struct SessionBlock: View {
    let session: Session
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var body: some View {
        let set = ui.collapsedSubs
        let run = session.subagents.filter { $0.running }
        let done = session.subagents.filter { !$0.running }
        VStack(alignment: .leading, spacing: 0) {
            SessionRow(session: session, store: store)
            BgGroup(owner: session.id, tasks: session.bg, indent: 26, ui: ui)
            if !run.isEmpty {
                SubagentToggle(label: L("В роботі · %@", "\(run.count)"), color: LightState.working.color,
                               collapsed: !Geo.runOpen(session.id, set)) {
                    let k = Geo.runKey(session.id)
                    if ui.collapsedSubs.contains(k) { ui.collapsedSubs.remove(k) } else { ui.collapsedSubs.insert(k) }
                }
                if Geo.runOpen(session.id, set) { agentList(run) }
            }
            if !done.isEmpty {
                SubagentToggle(label: L("Готово · %@", "\(done.count)"), color: T.muted,
                               collapsed: !Geo.doneOpen(session.id, set)) {
                    let k = Geo.doneKey(session.id)
                    if ui.collapsedSubs.contains(k) { ui.collapsedSubs.remove(k) } else { ui.collapsedSubs.insert(k) }
                }
                if Geo.doneOpen(session.id, set) { agentList(done) }
            }
        }
    }

    @ViewBuilder
    func agentList(_ list: [SubAgent]) -> some View {
        ForEach(Array(list.prefix(Geo.maxSubRows))) { a in
            SubagentRow(agent: a, onTap: { store.open(session) })
            BgGroup(owner: a.id, tasks: a.bg, indent: 46, ui: ui)
        }
        if list.count > Geo.maxSubRows {
            Text(L("і ще %@…", "\(list.count - Geo.maxSubRows)"))
                .font(mono(10.5))
                .foregroundColor(T.ink.opacity(0.4))
                .padding(.leading, 38)
                .frame(height: Geo.moreH)
        }
    }
}
