// Treebits — Housing

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Стовпчик корпусів: зверху шапка «Treebits» з налаштуваннями, під нею по корпусу на кожного запущеного агента
struct HousingStack: View {
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var body: some View {
        let _ = ui.lamp                       // перемальовувати при зміні розміру
        let vendors = store.vendors
        let size = Geo.stack(vendors.count)
        VStack(spacing: 0) {
            StackTitle(ui: ui)
            ForEach(vendors) { v in
                VendorHousing(vendor: v, store: store, ui: ui)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(ChromeBackground(fill: T.bg, glow: true))
        .overlay(alignment: .top) { if Theme.current.asgard { RuneStrip(text: "ᚠᚢᚦᚨᚱᚲ", size: 6).padding(.top, 0.5) } }
        .overlay(alignment: .bottom) { if Theme.current.asgard { RuneStrip(text: "ᚷᚹᚺᚾᛁᛃ", size: 6).padding(.bottom, 0) } }
        .clipShape(chromeShape())
        .contentShape(Rectangle())
        .gesture(windowDrag())
        .transaction { $0.animation = nil }
    }
}

/// Шапка над стовпчиком: назва Treebits, навпроти — шестерня налаштувань. Не належить жодному агенту;
/// за неї, як і за корпус, можна тягнути вікно
struct StackTitle: View {
    @ObservedObject var ui: UIState
    @State private var hover = false

    var titleColor: Color { Theme.current.kind == .native ? T.text : (Theme.current.asgard ? Theme.gold : T.amber) }

    var body: some View {
        let on = ui.showSettings && ui.expanded
        let r: CGFloat = Theme.current.kind == .native ? 5 : (Theme.current.asgard ? 2 : 0)
        HStack(spacing: 4) {
            Text(Theme.current.asgard ? "Treebits" : up("Treebits"))
                .font(Theme.current.asgard ? titleFont(10) : mono(Theme.current.upper ? 9.5 : 10.5, .bold))
                .tracking(Theme.current.upper ? 0.4 : 0)
                .foregroundColor(titleColor)
                .shadow(color: Theme.current.asgard ? Theme.gold.opacity(0.5) : .clear, radius: 3)
                .lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
                .help("Treebits \(appVersion)")
            Spacer(minLength: 2)
            Button { ui.tapSettings() } label: {
                SettingsIcon(active: on, size: 11)
                    .frame(width: 13, height: 13)
                    .frame(width: 20, height: 18)
                    .background(RoundedRectangle(cornerRadius: r, style: .continuous)
                        .fill(on ? T.amber : T.ink.opacity(hover ? 0.08 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 }
            .help(L("Налаштування") + " · Treebits \(appVersion)")
            .accessibilityLabel(L("Налаштування"))
        }
        .padding(.leading, 8).padding(.trailing, 5)
        .frame(height: Geo.titleBarH)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
        .padding(.top, Theme.current.asgard ? 8 : 0)     // в «Асгарді» над шапкою рядок рун
        .frame(height: Geo.stackHeadH, alignment: .bottom)
    }
}

/// Корпус одного агента (завжди однакового розміру): назва, матриця з персонажем, лічильники
struct VendorHousing: View {
    let vendor: Vendor
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var selected: Bool { ui.expanded && !ui.showSettings && ui.vendor == vendor }

    /// Чотири лічильники завжди: потребує уваги · готово · в роботі · неактивні
    var counters: [(n: Int, color: Color, name: String, group: SessionGroup)] {
        let v = vendor
        let errors = store.errored.filter { $0.vendor == v }.count
        let attention = store.count(.blocked, v) + store.count(.info, v) + errors
        return [
            // червоний, якщо є питання чи помилка; жовтий, якщо лише «в чаті»
            (attention, (store.count(.blocked, v) + errors) > 0 ? Mood.confused.color : Mood.waving.color, L("Потребує уваги"), .attention),
            (store.count(.done, v), Mood.happy.color, L("Готово"), .done),
            (store.count(.working, v), Mood.working.color, L("В роботі"), .working),
            (max(0, store.count(.idle, v) - errors), Mood.sleeping.color, L("Неактивні"), .idle),
        ]
    }

    /// Лічильник поточної вкладки обведено; сірий — і для «На паузі»
    func counterOn(_ g: SessionGroup) -> Bool {
        let t = ui.currentTab(store.sessions)
        return t == g || (g == .idle && t == .paused)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(up(store.sessions.isEmpty ? L("Ніхто не працює") : vendor.name))
                    .font(Theme.current.asgard ? titleFont(store.sessions.isEmpty ? 8.5 : 10) : mono(store.sessions.isEmpty ? 8.5 : 10, .bold))
                    .tracking(Theme.current.upper ? (store.sessions.isEmpty ? 0.3 : 1) : 0)
                    .foregroundColor(Theme.current.kind == .native ? T.text : (Theme.current.asgard ? Theme.gold : T.amber))
                    .shadow(color: Theme.current.asgard ? Theme.gold.opacity(0.5) : .clear, radius: 3)
                    .lineLimit(1)
                    .fixedSize()
                if Theme.current.kind == .cyber && !store.sessions.isEmpty { CyberTag(alert: store.count(.blocked) > 0) }
            }
            .frame(height: Geo.labelH)
            .padding(.bottom, 6)
            LEDMatrix(mood: store.sessions.isEmpty ? .den : store.mood(vendor), dot: Geo.dot, vendor: vendor)
                .padding(5)
                .background(Theme.current.kind == .native
                            ? AnyView(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black))
                            : AnyView(RoundedRectangle(cornerRadius: Theme.current.asgard ? 2 : 0).fill(T.screen)))
                .overlay(Theme.current.kind == .native
                         ? AnyView(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(T.line, lineWidth: 1))
                         : AnyView(Rectangle().stroke(Theme.current.kind == .cyber ? T.cyan.opacity(0.4) : T.line, lineWidth: 1)))
                .contentShape(Rectangle())
                .gesture(windowDrag())
                .simultaneousGesture(TapGesture().onEnded { ui.tapMatrix(vendor) })
                .help(tip)
                .padding(.bottom, 8)
            HStack(spacing: 3) {
                ForEach(counters, id: \.name) { item in
                    Text("\(item.n)")
                        .font(mono(9.5, .bold))
                        .foregroundColor(item.n > 0 ? Color.black.opacity(0.85) : T.muted.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: Geo.counterH, maxHeight: Geo.counterH)
                        .background(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 4 : (Theme.current.asgard ? 2 : 0), style: .continuous)
                                        .fill(item.n > 0 ? item.color : (Theme.current.asgard ? Color(hex: 0x2a2216) : T.line)))
                        .overlay(Rectangle().stroke(T.ink.opacity(selected && counterOn(item.group) ? 0.9 : 0), lineWidth: 1))
                        .animation(.easeInOut(duration: 0.2), value: item.n)
                        .animation(.easeInOut(duration: 0.2), value: item.color)
                        .contentShape(Rectangle())
                        .onTapGesture { ui.tapCounter(item.group, vendor: vendor, sessions: store.sessions) }
                        .help(L("%@ · %@: %@. Клікни, щоб відкрити вкладку", "\(vendor.title)", "\(item.name)", "\(item.n)"))
                }
            }
            .frame(maxWidth: .infinity, minHeight: Geo.counterH, maxHeight: Geo.counterH)
            liveChips.padding(.top, 5)
        }
        .padding(Geo.housingPad)
        .frame(width: Geo.housingW, height: Geo.unitH, alignment: .top)
        .background(selected ? T.selected : Color.clear)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    /// Чипи під лічильниками: ⑂ саб-агенти в роботі, >_ фонові процеси; нуль приглушений. Клік — вкладка «В роботі».
    var liveChips: some View {
        let live = LiveCounts(store.sessions.filter { $0.vendor == vendor })
        return HStack(spacing: 3) {
            housingChip(AnyView(Image(systemName: "arrow.triangle.branch").font(.system(size: 8, weight: .semibold))),
                        live.agents, Color(hex: 0x6fd8ff), L("Саб-агенти в роботі: %@", "\(live.agents)"))
            housingChip(AnyView(Text(">_").font(.system(size: 8, weight: .bold, design: .monospaced))),
                        live.bg, bgTint, L("Фонові процеси: %@", "\(live.bg)"))
        }
        .frame(height: Geo.chipH)
    }

    func housingChip(_ icon: AnyView, _ n: Int, _ color: Color, _ tip: String) -> some View {
        let r: CGFloat = Theme.current.kind == .native ? 4 : (Theme.current.asgard ? 2 : 0)
        return HStack(spacing: 3) {
            icon
            Text("\(n)").font(mono(9.5, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundColor(n > 0 ? color : T.muted.opacity(0.6))
        .frame(maxWidth: .infinity, minHeight: Geo.chipH, maxHeight: Geo.chipH)
        .background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(T.cell))
        .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(T.line, lineWidth: 1))
        .animation(.easeInOut(duration: 0.2), value: n)
        .contentShape(Rectangle())
        .onTapGesture { ui.tapCounter(.working, vendor: vendor, sessions: store.sessions) }
        .help(tip)
    }

    var tip: String {
        let n = store.sessions.filter { $0.vendor == vendor }.count
        return (n == 0 ? L("Немає активних сесій %@", "\(vendor.title)") : L("Сесій %@: %@. Клікни, щоб розгорнути", "\(vendor.title)", "\(n)"))
            + L("\n⌘⇧K — показати / сховати панель")
    }
}
