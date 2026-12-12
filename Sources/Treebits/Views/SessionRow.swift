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
        case .paused: return "ᛜ"
        }
    }

    var statusColor: Color {
        if session.apiError != nil { return T.orange }
        if session.control == .pausing { return LightState.paused.boardColor }
        return session.display.boardColor
    }

    var stopped: Bool { if case .stopped = session.control { return true }; return false }
    /// Живі сигнали: смуга зліва, пульсуюча точка, бігуча лінія внизу, «N с тому» біля дії
    var live: Bool { session.display == .working && session.control == .none && session.apiError == nil }
    /// Сесію можна поставити на паузу чи зупинити: Claude Code, що зараз працює
    var canControl: Bool { session.controllable && session.display == .working && session.control == .none }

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
                    if let m = session.model { ModelTag(text: m) }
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
                            if canControl {
                                controlButton("pause.fill", tint: T.ink, help: L("Пауза: доробить поточний крок і зупиниться")) { store.pause(session) }
                            }
                            if canControl || session.control == .pausing {
                                controlButton("stop.fill", tint: LightState.blocked.boardColor,
                                              help: session.control == .pausing ? L("Стоп зараз, не чекати кінця кроку")
                                                                                 : L("Стоп: заморозити сесію з усіма процесами; «Продовжити» відновить з того самого місця")) {
                                    store.freeze(session)
                                }
                            }
                            if canControl || session.control == .pausing {
                                Rectangle().fill(T.line).frame(width: 1, height: 12).padding(.horizontal, 2)
                            }
                            quickButton("arrow.up.forward.app", help: L("Перейти в термінал сесії")) { store.open(session) }
                            quickButton("folder", help: L("Відкрити папку проєкту у Finder")) {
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
                HStack(spacing: 5) {
                    if live { Pulse(color: statusColor, size: 6) }
                    TypingText(text: detail, font: mono(11), color: T.dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if live {
                        Ticker(1) { _ in
                            Text("· " + formatSince(session.updatedAt))
                                .font(mono(10.5))
                                .foregroundColor(T.muted)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .help(L("Остання подія від агента"))
                    }
                }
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
                    .padding(.trailing, session.display == .paused ? 100 : 0)     // місце під «Продовжити»
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Geo.rowH, maxHeight: Geo.rowH, alignment: .topLeading)
        .overlay(alignment: .bottomTrailing) {
            if session.display == .paused {
                Button { store.resume(session) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: store.restoring.contains(session.id) ? "hourglass" : "play.fill").font(.system(size: 8, weight: .bold))
                        Text(up(L("Продовжити"))).font(mono(9.5, .bold))
                    }
                    .foregroundColor(Color.black.opacity(0.85))
                    .padding(.horizontal, 7)
                    .frame(height: 18)
                    .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 5 : 0, style: .continuous).fill(LightState.done.boardColor))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(6)
                .help(stopped ? L("Розморозити процеси сесії: вона продовжить з того самого місця")
                              : L("Надіслати в сесію «%@»", Restorer.message))
            } else if session.apiError != nil {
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
        .overlay(alignment: .leading) {
            // у «Кіберпанку» смуга стану вже є в тлі
            if live && Theme.current.kind != .cyber {
                RoundedRectangle(cornerRadius: 1.5).fill(statusColor).frame(width: 3).padding(.vertical, 10)
            }
        }
        .overlay(alignment: .bottom) {
            if live { Sweep(color: statusColor).padding(.horizontal, Theme.current.kind == .native ? 6 : 0) }
        }
        .background(FlapBackground(hover: hover, state: statusColor))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeInOut(duration: 0.15)) { hover = h } }
        .onTapGesture { store.open(session) }
        .help(L("%@\nТермінал: %@ · %@ · pid %@", "\(session.cwd)", "\(session.termProgram ?? L("невідомо"))", "\(session.tty ?? L("без tty"))", "\(session.pid)"))
        .contextMenu {
            Button(L("Перейти в термінал")) { store.open(session) }
            Button(L("Позначити як неактивну")) { store.acknowledge(session) }
            if canControl {
                Divider()
                Button(L("Пауза")) { store.pause(session) }
                Button(L("Стоп")) { store.freeze(session) }
            } else if session.control == .pausing {
                Divider()
                Button(L("Скасувати паузу")) { store.resume(session) }
                Button(L("Стоп")) { store.freeze(session) }
            } else if session.display == .paused {
                Divider()
                Button(L("Продовжити")) { store.resume(session) }
            }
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

    /// Кнопка паузи чи стопу при наведенні
    func controlButton(_ symbol: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(tint.opacity(0.9))
                .frame(width: 20, height: 17)
                .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 4 : 0, style: .continuous).fill(T.ink.opacity(0.1)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    /// Кнопка-іконка при наведенні; назва — у підказці
    func quickButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(T.amber)
                .frame(width: 22, height: 17)
                .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 4 : 0, style: .continuous).fill(T.amber.opacity(0.16)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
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
        if session.control == .pausing { return L("Пауза після кроку…") }
        switch session.display {
        case .paused:
            if case .stopped(let at) = session.control {
                return L("Зупинено · %@", "\(formatDuration(now.timeIntervalSince(at)))")
            }
            return L("На паузі · %@", "\(formatDuration(now.timeIntervalSince(session.pausedAt ?? session.stateSince ?? session.updatedAt)))")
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
        if let b = session.branch { parts.append("⎇ \(b)") }
        if session.contextTokens > 0 { parts.append(L("контекст %@", "\(formatTokens(session.contextTokens))")) }
        if session.outputTokens > 0 { parts.append(L("вивід %@", "\(formatTokens(session.outputTokens))")) }
        if session.display == .done, let d = session.taskDuration { parts.append(L("за %@", "\(formatDuration(d))")) }
        return parts.joined(separator: " · ")
    }

    /// Короткий текст: що саме зараз відбувається
    var detail: String {
        if let err = session.apiError { return err }
        if session.control == .pausing {
            return L("Доробляє: %@ · далі зупиниться", session.activity ?? L("поточний крок"))
        }
        switch session.display {
        case .paused:
            if case .stopped(let at) = session.control {
                return L("Зупинено о %@ · продовжить з того самого місця", hhmm.string(from: at))
            }
            return session.activity.map { L("На паузі після: %@", $0) } ?? L("На паузі")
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

/// Бігуча лінія внизу робочої сесії
struct Sweep: View {
    let color: Color
    var period = 2.2
    var body: some View {
        GeometryReader { g in
            Ticker(1.0 / 24) { t in
                let p = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                let w = g.size.width * 0.3
                LinearGradient(colors: [color.opacity(0), color, color.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: w, height: 2)
                    .offset(x: -w + CGFloat(p) * (g.size.width + w))
            }
        }
        .frame(height: 2)
        .clipped()
        .allowsHitTesting(false)
    }
}

struct SessionBlock: View {
    let session: Session
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SessionRow(session: session, store: store)
            ForEach(Tree.rows(session, collapsed: ui.collapsedSubs)) { row in
                TreeRowView(row: row, session: session, store: store, ui: ui)
            }
        }
    }
}
