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
        let list = ui.visible(store.sessions)
        let size = Geo.panel(list, collapsed: ui.collapsedSubs)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(Theme.current.asgard ? (store.sessions.isEmpty ? L("Сесії") : L("%@ · сесії", "\(ui.vendor.name.capitalized)"))
                     : up(store.sessions.isEmpty ? L("Сесії") : L("%@ · сесії", "\(ui.vendor.name)")))
                    .font(titleFont(12))
                    .foregroundColor(Theme.current.kind == .native ? T.text : (Theme.current.asgard ? Theme.gold : T.amber))
                Text("\(list.count)")
                    .font(mono(11, .medium))
                    .foregroundColor(T.muted)
                if let f = ui.filter {
                    Button { ui.filter = nil } label: {
                        HStack(spacing: 4) {
                            Text(up(L("Фільтр: %@", "\(f.title)"))).font(mono(10, .bold))
                            Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                        }
                        .foregroundColor(T.onAccent)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 9 : 0).fill(T.amber))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(L("Зняти фільтр"))
                }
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
                Text(ui.filter != nil ? L("У цьому фільтрі зараз порожньо.")
                     : (store.sessions.isEmpty ? L("Сесій немає. Жоден агент зараз не працює.")
                        : L("Немає активних сесій %@.", "\(ui.vendor.title)")))
                    .font(mono(11.5))
                    .foregroundColor(T.dim)
                    .padding(.horizontal, 14)
                    .frame(height: Geo.emptyH)
            } else {
                HStack(spacing: 8) {
                    Text(up(L("Час"))).frame(width: 42, alignment: .leading)
                    Text(up(L("Проєкт · стан")))
                    Spacer()
                }
                .font(mono(10, .medium))
                .foregroundColor(T.muted)
                .padding(.horizontal, 14)
                .frame(height: Geo.colHeaderH)
                .overlay(alignment: .bottom) {
                    if Theme.current.asgard { BifrostLine().padding(.horizontal, 6) }
                    else { Rectangle().fill(Theme.current.kind == .native ? T.line : T.amber).frame(height: 1).padding(.horizontal, 6) }
                }

                ScrollView(.vertical, showsIndicators: list.count > Geo.maxRows) {
                    VStack(spacing: Geo.rowGap) {
                        ForEach(Geo.listItems(list)) { item in
                            switch item {
                            case .section(let g, let sessions):
                                SectionHeader(group: g, sessions: sessions)
                            case .session(let s):
                                SessionBlock(session: s, store: store, ui: ui)
                                    .opacity(sessionGroup(s) == .idle ? 0.62 : 1)   // неактивні — на другому плані
                            }
                        }
                    }
                    .padding(6)
                }
                .scrollDisabled(list.count <= Geo.maxRows)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(PanelBackground())
        .modifier(PhosphorGlow())
    }
}

/// Заголовок розділу списку: кольорова точка, назва, кількість і лінія до краю
struct SectionHeader: View {
    let group: SessionGroup
    let sessions: [Session]

    var color: Color {
        switch group {
        // як лічильник: червоний, а якщо лише «в чаті» — жовтий
        case .attention: return sessions.contains { $0.display != .info } ? LightState.blocked.color : LightState.info.color
        case .done: return LightState.done.color
        case .working: return LightState.working.color
        case .idle: return T.muted
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(up(group.title)).font(mono(10, .bold)).foregroundColor(group == .idle ? T.muted : color)
            Text("\(sessions.count)").font(mono(10, .medium)).foregroundColor(T.muted)
            Rectangle().fill(T.line).frame(height: 1)
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .padding(.top, 6)
        .frame(height: Geo.sectionH, alignment: .center)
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
