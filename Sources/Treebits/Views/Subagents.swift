// Treebits — Subagents

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Рядок дерева під сесією. Дерево плоске: рядки йдуть один за одним, а лінії кожен малює сам —
/// свою гілку й стовбури предків, що тягнуться далі вниз. Так лінії не рвуться між рядками.
struct TreeRow: Identifiable {
    enum Kind {
        /// «В роботі» / «Готово» зі зведенням: скільки саб-агентів, скільки фонових процесів і скільки з них упало
        case group(working: Bool, agents: Int, bg: Int, fail: Int, open: Bool)
        case agent(SubAgent, open: Bool)
        case bg(BgTask)
        case more(Int)
    }
    let id: String
    let kind: Kind
    let level: Int            // 0 — заголовок групи, 1 — саб-агент чи процес сесії, 2 — процес саб-агента
    let guides: [Bool]        // guides[a]: чи тягнеться стовбур рівня a повз цей рядок
    let last: Bool            // останній серед братів: гілка закінчується на ньому
    let openKids: Bool        // від значка вниз іде стовбур до розгорнутих дітей

    var height: CGFloat {
        switch kind {
        case .group, .more: return Geo.subToggleH
        case .agent: return Geo.subRowH
        case .bg(let t): return Geo.bgRowHeight(t)
        }
    }
}

enum Tree {
    static let x0: CGFloat = 30            // центр значка рівня 0 = стовбур рівня 1
    static let step: CGFloat = 24
    static let elbowY: CGFloat = 11        // висота гілки: середина першого рядка
    static func x(_ level: Int) -> CGFloat { x0 + step * CGFloat(level) }
    static func titleX(_ level: Int) -> CGFloat { x(level) + 13 }

    /// Саб-агенту запитали паузу з Treebits
    static func held(_ s: Session, _ a: SubAgent) -> Bool { a.agentId.map { s.pausedAgents.contains($0) } ?? false }

    /// Лічильники стану фонових процесів: працюють · готово · впали
    static func counts(_ tasks: [BgTask]) -> (run: Int, ok: Int, fail: Int) {
        (tasks.filter { $0.end == nil }.count, tasks.filter { $0.end?.ok == true }.count, tasks.filter { $0.end.map { !$0.ok } ?? false }.count)
    }

    /// Рядки дерева сесії: «В роботі» (саб-агенти й фонові процеси, що працюють) і «Готово» (те, що завершилось).
    /// Процеси саб-агента висять під ним. «В роботі» розгорнута, доки не згорнули; «Готово» — навпаки.
    static func rows(_ s: Session, collapsed set: Set<String>) -> [TreeRow] {
        var out: [TreeRow] = []
        // неактивна сесія — без дерева; лишається лише те, що ще працює (наприклад, сервер у фоні)
        let idle = sessionGroup(s) == .idle
        let groups: [(working: Bool, agents: [SubAgent], bg: [BgTask], open: Bool)] = [
            // саб-агент на паузі лишається в «В роботі»: він не завершив задачу
            (true, s.subagents.filter { $0.running || held(s, $0) }, s.bg.filter { $0.end == nil }, Geo.runOpen(s.id, set)),
            (false, s.subagents.filter { !$0.running && !held(s, $0) }, s.bg.filter { $0.end != nil }, Geo.doneOpen(s.id, set)),
        ]
        for g in groups where !(g.agents.isEmpty && g.bg.isEmpty) && !(idle && !g.working) {
            let tag = g.working ? "run" : "done"
            out.append(TreeRow(id: "\(s.id):\(tag)", kind: .group(working: g.working, agents: g.agents.count, bg: g.bg.count, fail: counts(g.bg).fail, open: g.open),
                               level: 0, guides: [], last: true, openKids: g.open))
            guard g.open else { continue }
            // діти групи: саб-агенти, «і ще…», фонові процеси, «і ще…»
            var kids: [(TreeRow.Kind, String)] = g.agents.prefix(Geo.maxSubRows).map { a in
                (.agent(a, open: !set.contains(Geo.bgKey(a.id))), a.id)
            }
            if g.agents.count > Geo.maxSubRows { kids.append((.more(g.agents.count - Geo.maxSubRows), "\(s.id):\(tag):more-a")) }
            kids += g.bg.prefix(Geo.maxBgRows).map { (.bg($0), "\(s.id):\($0.id)") }
            if g.bg.count > Geo.maxBgRows { kids.append((.more(g.bg.count - Geo.maxBgRows), "\(s.id):\(tag):more-b")) }
            for (i, k) in kids.enumerated() {
                let last = i == kids.count - 1
                var openKids = false
                if case .agent(let a, let open) = k.0 { openKids = open && !a.bg.isEmpty }
                out.append(TreeRow(id: k.1, kind: k.0, level: 1, guides: [], last: last, openKids: openKids))
                guard openKids, case .agent(let a, _) = k.0 else { continue }
                var sub: [(TreeRow.Kind, String)] = a.bg.prefix(Geo.maxBgRows).map { (.bg($0), "\(a.id):\($0.id)") }
                if a.bg.count > Geo.maxBgRows { sub.append((.more(a.bg.count - Geo.maxBgRows), "\(a.id):more")) }
                for (j, t) in sub.enumerated() {
                    out.append(TreeRow(id: t.1, kind: t.0, level: 2, guides: [!last], last: j == sub.count - 1, openKids: false))
                }
            }
        }
        return out
    }
}

/// Лінії дерева для одного рядка
struct TreeLines: View {
    let row: TreeRow
    var body: some View {
        Canvas { ctx, size in
            let c = GraphicsContext.Shading.color(T.ink.opacity(0.2))
            func v(_ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat) { ctx.fill(Path(CGRect(x: x.rounded(.down), y: y0, width: 1, height: y1 - y0)), with: c) }
            for (a, on) in row.guides.enumerated() where on { v(Tree.x(a), 0, size.height) }
            if row.level > 0 {
                let sx = Tree.x(row.level - 1)
                v(sx, 0, row.last ? Tree.elbowY + 1 : size.height)
                let hasChevron: Bool = { if case .agent(let a, _) = row.kind { return !a.bg.isEmpty }; return false }()
                let end = Tree.x(row.level) - (hasChevron ? 21 : 9)
                ctx.fill(Path(CGRect(x: sx.rounded(.down), y: Tree.elbowY, width: max(0, end - sx), height: 1)), with: c)
            }
            if row.openKids { v(Tree.x(row.level), Tree.elbowY + (row.level == 0 ? 5 : 8), size.height) }
        }
        .allowsHitTesting(false)
    }
}

/// Шеврон згортання — перед значком, як у заголовку групи
struct Chevron: View {
    let open: Bool
    var color: Color = T.muted
    var body: some View {
        Image(systemName: open ? "chevron.down" : "chevron.right")
            .font(.system(size: 8, weight: .bold))
            .foregroundColor(color)
            .frame(width: 10, height: 10)
    }
}

/// Значок стану фонового процесу: >_ з точкою, що блимає, поки працює; ✓ або ✕ у кружку, коли завершився
struct BgIcon: View {
    let task: BgTask
    var body: some View {
        if let e = task.end {
            StateDot(ok: e.ok, size: 12)
        } else {
            ZStack(alignment: .topTrailing) {
                Text(">_").font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundColor(bgTint)
                    .frame(width: 14, height: 14)
                Pulse(color: bgTint, size: 4).offset(x: 1, y: 0)
            }
            .frame(width: 14, height: 14)
        }
    }
}

/// Колір фонових процесів: бурштиновий, як чип >_ на корпусі; у тематичних стилях — їхній акцент
var bgTint: Color { Theme.current.kind == .native ? Color(hex: 0xffb340) : T.amber }

/// Кружок ✓ / ✕
struct StateDot: View {
    let ok: Bool
    var size: CGFloat = 12
    var color: Color { ok ? LightState.done.color : LightState.blocked.color }
    var body: some View {
        Image(systemName: ok ? "checkmark" : "xmark")
            .font(.system(size: size * 0.5, weight: .heavy))
            .foregroundColor(color)
            .frame(width: size, height: size)
            .background(Circle().fill(color.opacity(0.2)))
    }
}

/// Точка, що повільно блимає, поки щось працює
struct Pulse: View {
    let color: Color
    var size: CGFloat = 5
    var body: some View {
        Ticker(0.7) { t in
            let on = Int(t.date.timeIntervalSinceReferenceDate / 0.7) % 2 == 0
            Circle().fill(color).frame(width: size, height: size).opacity(on ? 1 : 0.35)
                .animation(.easeInOut(duration: 0.6), value: on)
        }
    }
}

/// Зведення схованих процесів: значок стану й кількість, пари не налазять одна на одну
struct BgCounts: View {
    let run: Int, ok: Int, fail: Int
    var body: some View {
        HStack(spacing: 8) {
            if run > 0 {
                pair(AnyView(Pulse(color: bgTint, size: 4).frame(width: 11, height: 11).background(Circle().fill(bgTint.opacity(0.2)))), run, bgTint)
            }
            if ok > 0 { pair(AnyView(StateDot(ok: true, size: 11)), ok, LightState.done.color) }
            if fail > 0 { pair(AnyView(StateDot(ok: false, size: 11)), fail, LightState.blocked.color) }
        }
        .fixedSize()
        .help(L("Фонові процеси: працюють %@, готово %@, впали %@", "\(run)", "\(ok)", "\(fail)"))
    }
    func pair(_ icon: AnyView, _ n: Int, _ c: Color) -> some View {
        HStack(spacing: 3) {
            icon
            Text("\(n)").font(mono(9.5, .bold)).foregroundColor(c).monospacedDigit()
        }
    }
}

/// Зведення в заголовку групи: ⑂ саб-агенти, >_ фонові процеси, ✕ упали — однаково в кожній сесії
struct GroupCounts: View {
    let agents: Int, bg: Int, fail: Int
    var dim = false

    var body: some View {
        HStack(spacing: 8) {
            if agents > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.triangle.branch").font(.system(size: 8.5, weight: .semibold))
                    Text("\(agents)").font(mono(10, .bold)).monospacedDigit()
                }
                .foregroundColor(Color(hex: 0x6fd8ff).opacity(dim ? 0.6 : 1))
                .help(L("Саб-агенти: %@", "\(agents)"))
            }
            if bg > 0 {
                HStack(spacing: 3) {
                    Text(">_").font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    Text("\(bg)").font(mono(10, .bold)).monospacedDigit()
                }
                .foregroundColor(bgTint.opacity(dim ? 0.6 : 1))
                .help(L("Фонові процеси: %@", "\(bg)"))
            }
            if fail > 0 {
                HStack(spacing: 3) {
                    StateDot(ok: false, size: 11)
                    Text("\(fail)").font(mono(10, .bold)).foregroundColor(LightState.blocked.color).monospacedDigit()
                }
                .help(L("Впали: %@", "\(fail)"))
            }
        }
        .fixedSize()
    }
}

/// Тег моделі: «Opus 4.6», «Sonnet 4.5»
struct ModelTag: View {
    let text: String
    var body: some View {
        Text(text)
            .font(mono(9, .bold))
            .foregroundColor(T.ink.opacity(0.8))
            .lineLimit(1)
            .padding(.horizontal, 4)
            .frame(height: 14)
            .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 3.5 : 0, style: .continuous).fill(T.ink.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 3.5 : 0, style: .continuous).stroke(T.ink.opacity(0.16), lineWidth: 1))
            .fixedSize()
            .help(L("Модель"))
    }
}

/// Один рядок дерева
struct TreeRowView: View {
    let row: TreeRow
    let session: Session
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState
    @State private var hover = false

    func toggle(_ key: String) {
        if ui.collapsedSubs.contains(key) { ui.collapsedSubs.remove(key) } else { ui.collapsedSubs.insert(key) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TreeLines(row: row)
            content
        }
        .frame(maxWidth: .infinity, minHeight: row.height, maxHeight: row.height, alignment: .topLeading)
    }

    /// Значок рівня: центр на Tree.x(level), посередині першого рядка
    func icon<V: View>(_ v: V) -> some View {
        v.frame(width: 14, height: 14).offset(x: Tree.x(row.level) - 7, y: Tree.elbowY - 7)
    }

    func miniButton(_ symbol: String, _ tint: Color, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 7.5, weight: .bold))
                .foregroundColor(tint.opacity(0.9))
                .frame(width: 18, height: 15)
                .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 4 : 0, style: .continuous).fill(tint.opacity(0.16)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    func chevron(open: Bool, color: Color = T.muted, action: @escaping () -> Void) -> some View {
        Button(action: action) { Chevron(open: open, color: color).frame(width: 16, height: 18).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .offset(x: Tree.x(row.level) - 22, y: Tree.elbowY - 9)
            .help(open ? L("Згорнути") : L("Розгорнути"))
    }

    @ViewBuilder var content: some View {
        switch row.kind {
        case .group(let working, let agents, let bg, let fail, let open):
            let color = working ? LightState.working.color : T.muted
            let key = working ? Geo.runKey(session.id) : Geo.doneKey(session.id)
            ZStack(alignment: .topLeading) {
                Chevron(open: open, color: color.opacity(0.8)).offset(x: Tree.x(0) - 19, y: Tree.elbowY - 5)
                icon(Group {
                    if working { Circle().fill(color).frame(width: 6, height: 6) }
                    else { Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundColor(LightState.done.color) }
                })
                HStack(spacing: 8) {
                    Text(up(working ? L("В роботі") : L("Готово")))
                        .font(mono(10.5, .medium)).foregroundColor(color)
                    GroupCounts(agents: agents, bg: bg, fail: fail, dim: !working)
                }
                .frame(height: Geo.subToggleH)
                .padding(.leading, Tree.titleX(0) - 3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture { toggle(key) }

        case .agent(let a, let open):
            let held = Tree.held(session, a)
            let canPause = session.controllable && session.control == .none && a.running && a.agentId != nil && !held
            ZStack(alignment: .topLeading) {
                if !a.bg.isEmpty { chevron(open: open) { toggle(Geo.bgKey(a.id)) } }
                if held {
                    icon(Image(systemName: "pause.fill").font(.system(size: 8.5, weight: .bold)).foregroundColor(LightState.paused.boardColor))
                } else {
                    icon(Image(systemName: "arrow.triangle.branch").font(.system(size: 10, weight: .semibold))
                            .foregroundColor(a.running ? Color(hex: 0x6fd8ff) : T.muted))
                }
                AgentText(agent: a, collapsedCounts: open ? nil : Tree.counts(a.bg),
                          pause: held ? (a.agentId.map { session.agentsStopped.contains($0) } == true ? .paused : .pausing) : nil,
                          accessory: held ? AnyView(miniButton("play.fill", LightState.done.boardColor, L("Продовжити саб-агента")) { store.resumeAgent(session, a) })
                                     : (hover && canPause ? AnyView(miniButton("pause.fill", T.ink, L("Пауза саб-агента: доробить поточний крок і зупиниться")) { store.pauseAgent(session, a) }) : nil))
                    .padding(.leading, Tree.titleX(row.level))
                    .padding(.trailing, 8)
                    .padding(.vertical, 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(T.ink.opacity(hover ? 0.06 : 0)))
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .onTapGesture { store.open(session) }

        case .bg(let t):
            ZStack(alignment: .topLeading) {
                icon(BgIcon(task: t))
                BgText(task: t)
                    .padding(.leading, Tree.titleX(row.level))
                    .padding(.trailing, 8)
                    .padding(.vertical, 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(T.ink.opacity(hover && t.outputPath != nil ? 0.06 : 0)))
            .contentShape(Rectangle())
            .help([t.command, t.outputPath].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n"))
            .onHover { hover = $0 }
            .onTapGesture { openOutput(t.outputPath) }

        case .more(let n):
            Text(L("і ще %@…", "\(n)"))
                .font(mono(10))
                .foregroundColor(T.ink.opacity(0.4))
                .frame(height: Geo.subToggleH)
                .padding(.leading, Tree.x(row.level) - 7)
        }
    }
}

/// Назва, тег моделі й час саб-агента; під ними — що він робить або підсумок, а в згорнутого — його процеси
struct AgentText: View {
    enum Pause { case pausing, paused }
    let agent: SubAgent
    let collapsedCounts: (run: Int, ok: Int, fail: Int)?
    var pause: Pause? = nil
    var accessory: AnyView? = nil          // замість таймера: ⏸ при наведенні або ▶ на паузі

    var duration: TimeInterval { (agent.lastAt ?? agent.updatedAt).timeIntervalSince(agent.startedAt) }

    var line: String {
        switch pause {
        case .pausing?: return L("Доробляє крок, далі пауза")
        case .paused?: return agent.activity.map { L("На паузі після: %@", $0) } ?? L("На паузі")
        case nil: return agent.running ? (agent.activity ?? L("Думає…")) : doneLine
        }
    }

    /// Для завершених: «70.2k токенів · implementer · 3 хв тому»
    var doneLine: String {
        var parts: [String] = []
        if agent.tokens > 0 { parts.append(L("%@ токенів", "\(agent.tokens >= 1000 && agent.tokens < 1_000_000 ? String(format: "%.1fk", Double(agent.tokens) / 1000) : formatTokens(agent.tokens))")) }
        if let t = agent.type, !t.isEmpty, t != "general-purpose" { parts.append(t) }
        parts.append(formatAgo(agent.updatedAt))
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(agent.title)
                    .font(mono(11.5, .medium))
                    .foregroundColor(T.ink.opacity(agent.running ? 0.9 : 0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if let m = agent.model { ModelTag(text: m) }
                if let acc = accessory { acc } else {
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    Text(agent.running ? formatDuration(Date().timeIntervalSince(agent.startedAt))
                                       : (duration > 0 ? "✓ " + formatDuration(duration) : "✓"))
                        .font(mono(10))
                        .foregroundColor(agent.running ? LightState.working.color : LightState.done.color.opacity(0.85))
                        .lineLimit(1)
                        .fixedSize()
                }
                }
            }
            .frame(height: 20)
            HStack(spacing: 6) {
                Text(line)
                    .font(mono(10.5))
                    .foregroundColor(pause != nil ? LightState.paused.boardColor.opacity(0.9) : T.ink.opacity(agent.running ? 0.5 : 0.4))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if agent.running && pause == nil {
                    Ticker(1) { _ in
                        Text("· " + formatSince(agent.lastAt ?? agent.updatedAt))
                            .font(mono(10))
                            .foregroundColor(T.ink.opacity(0.4))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                Spacer(minLength: 4)
                if let c = collapsedCounts { BgCounts(run: c.run, ok: c.ok, fail: c.fail) }
            }
            .frame(height: 14, alignment: .bottom)
        }
    }
}

/// Назва й час фонового процесу або результат; під ними — останній рядок виводу
struct BgText: View {
    let task: BgTask

    var color: Color {
        guard let e = task.end else { return LightState.working.color }
        return e.ok ? LightState.done.color : LightState.blocked.color
    }

    /// «exit 1 · 2 хв тому», «зупинено · щойно»
    func result(_ e: BgEnd) -> String {
        let what: String
        if let c = e.exitCode, !(e.ok && c == 0) { what = "exit \(c)" }
        else if e.ok { what = L("готово") }
        else if e.status == "killed" || e.status == "stopped" { what = L("зупинено") }
        else { what = L("помилка") }
        return what + " · " + formatAgo(e.at ?? Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(task.title.replacingOccurrences(of: "\n", with: " "))
                    .font(mono(10.5, .medium))
                    .foregroundColor(T.ink.opacity(task.end == nil ? 0.8 : 0.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    Text(task.end.map(result) ?? formatDuration(Date().timeIntervalSince(task.startedAt)))
                        .font(mono(10))
                        .foregroundColor(color.opacity(task.end == nil ? 1 : 0.85))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(height: 20)
            if let line = task.lastLine {
                Text(line)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(T.ink.opacity(0.4))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(height: Geo.bgLineH, alignment: .bottom)
            }
        }
    }
}

/// Відкриває файл виводу фонового процесу в редакторі звичайного тексту за замовчуванням
func openOutput(_ path: String?) {
    guard let p = path, FileManager.default.fileExists(atPath: p) else { return }
    let url = URL(fileURLWithPath: p)
    if let app = NSWorkspace.shared.urlForApplication(toOpen: .plainText) {
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    } else {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
