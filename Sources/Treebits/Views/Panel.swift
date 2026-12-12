// Treebits — Panel

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

struct PanelBackground: View {
    var body: some View {
        ZStack {
            ChromeBackground(fill: T.panel)
            if Theme.current.kind == .matrix { GlyphRain().opacity(0.13).clipShape(chromeShape()) }
        }
    }
}

/// «Матриця»: ледь помітний дощ катакани й цифр за рядками панелі
struct GlyphRain: View {
    static let glyphs = Array("ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789").map(String.init)
    var body: some View {
        Ticker(0.12) { ctx in
            let t = Int(ctx.date.timeIntervalSinceReferenceDate / 0.12)
            Canvas { c, size in
                let step: CGFloat = 14
                let cols = Int(size.width / step) + 1, rows = Int(size.height / step) + 1
                for col in 0..<cols {
                    let seed = (col * 37 + col * col * 11) % 97
                    let speed = 1 + seed % 3
                    let len = 6 + seed % 9
                    let head = (t / speed + seed) % (rows + len)
                    for k in 0..<len {
                        let r = head - k
                        guard r >= 0 && r < rows else { continue }
                        let g = GlyphRain.glyphs[(col * 7 + r * 13 + (k == 0 ? t : 0)) % GlyphRain.glyphs.count]
                        let op = k == 0 ? 1.0 : max(0.15, 1 - Double(k) / Double(len))
                        c.draw(Text(g).font(.system(size: 11, design: .monospaced))
                                .foregroundColor(k == 0 ? Color(hex: 0xb8ffc8) : Color(hex: 0x00ff41).opacity(op)),
                               at: CGPoint(x: CGFloat(col) * step + 7, y: CGFloat(r) * step + 7))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct ExpandedView: View {
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var body: some View {
        let mine = ui.mine(store.sessions)
        let list = ui.visible(store.sessions)
        let size = Geo.panel(list, collapsed: ui.collapsedSubs)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(Theme.current.asgard ? (store.sessions.isEmpty ? L("Сесії") : L("%@ · сесії", "\(ui.vendor.name.capitalized)"))
                     : up(store.sessions.isEmpty ? L("Сесії") : L("%@ · сесії", "\(ui.vendor.name)")))
                    .font(titleFont(12))
                    .foregroundColor(Theme.current.kind == .native ? T.text : (Theme.current.asgard ? Theme.gold : T.amber))
                Text("\(mine.count)")
                    .font(mono(11, .medium))
                    .foregroundColor(T.muted)
                HeaderChips(sessions: mine) { ui.tab = .working }
                Spacer(minLength: 8)
                if store.hasErrors && ui.vendor == .claude {
                    Button { store.restoreAll() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
                            Text(up(L("Перезапустити всі"))).font(mono(10.5, .bold))
                        }
                        .foregroundColor(T.orange)
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .overlay(Rectangle().stroke(T.orange, lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(L("Ввести «%@» в усі сесії, що зупинились через помилку API", "\(Restorer.message)"))
                }
                Button { ui.expanded = false } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(T.dim)
                .help(L("Згорнути"))
            }
            .padding(.horizontal, 14)
            .frame(height: Geo.headerH)
            .contentShape(Rectangle())
            .gesture(windowDrag())

            Rectangle().fill(T.line).frame(height: 1)

            if list.isEmpty {
                Text(store.sessions.isEmpty ? L("Сесій немає. Жоден агент зараз не працює.")
                     : L("Немає активних сесій %@.", "\(ui.vendor.title)"))
                    .font(mono(11.5))
                    .foregroundColor(T.dim)
                    .padding(.horizontal, 14)
                    .frame(height: Geo.emptyH)
            } else {
                TabBar(ui: ui, sessions: mine)
                .overlay(alignment: .bottom) {
                    if Theme.current.asgard { BifrostLine().padding(.horizontal, 6) }
                    else { Rectangle().fill(Theme.current.kind == .native ? T.line : T.amber).frame(height: 1).padding(.horizontal, 6) }
                }

                // гортається, лише коли сесій більше, ніж вміщує панель
                if list.count > Geo.maxRows {
                    ScrollView(.vertical, showsIndicators: true) { rows(list) }
                } else {
                    rows(list)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(PanelBackground())
        .modifier(PhosphorGlow())
    }
}

extension ExpandedView {
    func rows(_ list: [Session]) -> some View {
        VStack(spacing: Geo.rowGap) {
            ForEach(list) { s in
                SessionBlock(session: s, store: store, ui: ui)
                    .opacity(sessionGroup(s) == .idle ? 0.62 : 1)   // неактивні — на другому плані
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }
}

/// Зведення в заголовку панелі: сесії в роботі, саб-агенти в роботі, фонові процеси, що працюють
struct HeaderChips: View {
    let sessions: [Session]
    var onTap: () -> Void = {}      // клік по чипу — вкладка «В роботі»

    var body: some View {
        let live = LiveCounts(sessions)
        let working = live.sessions, agents = live.agents, bg = live.bg
        HStack(spacing: 5) {
            if working > 0 {
                chip(AnyView(Circle().fill(LightState.working.color).frame(width: 6, height: 6)), working,
                     LightState.working.color, L("Сесії в роботі: %@", "\(working)"))
            }
            if agents > 0 {
                chip(AnyView(Image(systemName: "arrow.triangle.branch").font(.system(size: 9, weight: .semibold))), agents,
                     Color(hex: 0x6fd8ff), L("Саб-агенти в роботі: %@", "\(agents)"))
            }
            if bg > 0 {
                chip(AnyView(Text(">_").font(.system(size: 9, weight: .bold, design: .monospaced))), bg,
                     bgTint, L("Фонові процеси: %@", "\(bg)"))
            }
        }
        .fixedSize()
    }

    func chip(_ icon: AnyView, _ n: Int, _ color: Color, _ tip: String) -> some View {
        let r: CGFloat = Theme.current.kind == .native ? 6 : (Theme.current.asgard ? 2 : 0)
        return HStack(spacing: 4) {
            icon
            Text("\(n)").font(mono(10.5, .bold)).monospacedDigit()
        }
        .foregroundColor(color)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(T.cell))
        .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(T.line, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .help(tip)
    }
}

/// Вкладки панелі: значок стану, назва, кількість. «Увага» — лише коли в ній щось є.
struct TabBar: View {
    @ObservedObject var ui: UIState
    let sessions: [Session]     // усі сесії агента

    var body: some View {
        let current = Tabs.effective(ui.tab, sessions)
        HStack(spacing: 2) {
            ForEach(Tabs.shown(sessions), id: \.self) { g in
                let list = Tabs.sessions(g, sessions)
                TabButton(group: g, count: list.count, on: g == current, color: TabBar.color(g, list)) { ui.tab = g }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: Geo.tabBarH)
    }

    static func color(_ g: SessionGroup, _ list: [Session]) -> Color {
        switch g {
        // як лічильник: червоний, а якщо лише «в чаті» — жовтий
        case .attention: return list.contains { $0.display != .info } ? LightState.blocked.color : LightState.info.color
        case .done: return LightState.done.color
        case .working: return LightState.working.color
        case .paused: return LightState.paused.color
        case .idle: return T.muted
        }
    }
}

struct TabButton: View {
    let group: SessionGroup
    let count: Int
    let on: Bool
    let color: Color
    let action: () -> Void
    @State private var hover = false

    var native: Bool { Theme.current.kind == .native }

    @ViewBuilder var icon: some View {
        switch group {
        case .done: Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
        case .paused: Image(systemName: "pause.fill").font(.system(size: 8, weight: .bold))
        default: Circle().frame(width: 6, height: 6)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                icon.foregroundColor(count > 0 ? color : T.dim)
                Text(up(group.tabTitle))
                    .font(Theme.current.mono ? mono(10, .bold) : .system(size: 11.5, weight: .semibold))
                    .foregroundColor(on ? T.text : (count > 0 ? T.muted : T.dim))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("\(count)")
                    .font(mono(10.5, .bold))
                    .foregroundColor(count > 0 ? color : T.dim)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: Geo.tabBarH - 6)
            .background(
                Group {
                    if native { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? T.cellHover : (hover ? T.cell : .clear)) }
                    else { Rectangle().fill(on ? T.cellHover : (hover ? T.cell : .clear)) }
                }
            )
            .overlay(alignment: .bottom) {
                if on { Rectangle().fill(color).frame(height: 2).padding(.horizontal, native ? 6 : 0) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .onHover { hover = $0 && count > 0 }
        .help(L("%@: %@", group.title, "\(count)"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// «Матриця»: м'яке зелене світіння тексту
struct PhosphorGlow: ViewModifier {
    func body(content: Content) -> some View {
        if Theme.current.kind == .matrix { content.shadow(color: Color(hex: 0x00ff41).opacity(0.45), radius: 2.5) }
        else { content }
    }
}

/// Тло рядка сесії у поточному стилі
struct FlapBackground: View {
    var hover: Bool
    var state: Color = .clear
    var body: some View {
        switch Theme.current.kind {
        case .native:
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hover ? T.cellHover : T.cell)
        case .cyber:                                     // тло + неонова смужка кольору стану зліва
            ZStack(alignment: .leading) {
                Rectangle().fill(hover ? T.cellHover : T.cell)
                Rectangle().fill(state).frame(width: 3).shadow(color: state.opacity(0.9), radius: 4)
            }
        case .asgard:                                    // кам'яна плита
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: hover ? 0x2a2318 : 0x221c13), Color(hex: hover ? 0x1d1810 : 0x17130d)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(Color(hex: 0x3a2d18), lineWidth: 1))
        default:                                         // «розріз» посередині, як у перекидних літер
            ZStack {
                Rectangle().fill(hover ? T.cellHover : T.cell)
                Rectangle().fill(Color.black.opacity(0.85)).frame(height: 1)
            }
        }
    }
}

/// «Кіберпанк»: назва червоної сесії час від часу розщеплюється на пурпурову й блакитну
struct GlitchText: View {
    let text: String
    let font: Font
    let color: Color
    let active: Bool
    var body: some View {
        if active && Theme.current.kind == .cyber {
            Ticker(0.25) { tl in
                let k = Int(tl.date.timeIntervalSinceReferenceDate * 4)
                let on = k % 9 == 0 || k % 9 == 1
                ZStack {
                    if on {
                        Text(text).font(font).foregroundColor(T.magenta).offset(x: -1.5)
                        Text(text).font(font).foregroundColor(T.cyan).offset(x: 1.5)
                    }
                    Text(text).font(font).foregroundColor(color)
                }
            }
        } else {
            Text(text).font(font).foregroundColor(color)
        }
    }
}

/// «Кіберпанк»: новий текст «друкується» по літері з блоковим курсором
struct TypingText: View {
    let text: String
    let font: Font
    let color: Color
    @State private var shown = Int.max

    var body: some View {
        let typing = shown < text.count
        Text(String(text.prefix(shown)) + (typing ? "█" : ""))
            .font(font)
            .foregroundColor(color)
            .task(id: text) {
                guard Theme.current.kind == .cyber, shown != Int.max else { shown = text.count; return }
                for i in 0...text.count {
                    shown = i
                    try? await Task.sleep(nanoseconds: 22_000_000)
                    if Task.isCancelled { return }
                }
            }
    }
}
