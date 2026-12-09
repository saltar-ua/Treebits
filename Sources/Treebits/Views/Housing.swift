// Treebits — Housing

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Стовпчик корпусів: по одному на кожного запущеного агента, внизу один ключ налаштувань
struct HousingStack: View {
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var body: some View {
        let _ = ui.lamp                       // перемальовувати при зміні розміру
        let vendors = store.vendors
        let size = Geo.stack(vendors.count)
        VStack(spacing: 0) {
            ForEach(vendors) { v in
                VendorHousing(vendor: v, store: store, ui: ui)
            }
            Button { ui.tapSettings() } label: {
                let on = ui.showSettings && ui.expanded
                let shape = Theme.current.kind == .native ? AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) : AnyShape(Rectangle())
                SettingsIcon(active: on)
                    .frame(width: 30, height: 30)
                    .frame(maxWidth: .infinity, minHeight: Geo.setBtnH, maxHeight: Geo.setBtnH)
                    .background(shape.fill(on ? T.amber : (Theme.current.kind == .native ? T.cell : Color.clear)))
                    .overlay(shape.stroke(Theme.current.kind == .native ? T.line : T.amber, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Налаштування"))
            .padding(Geo.housingPad)
            .frame(height: Geo.wrenchH)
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
                        .overlay(Rectangle().stroke(T.ink.opacity(ui.filter == item.group && selected ? 0.9 : 0), lineWidth: 1))
                        .animation(.easeInOut(duration: 0.2), value: item.n)
                        .animation(.easeInOut(duration: 0.2), value: item.color)
                        .contentShape(Rectangle())
                        .onTapGesture { ui.tapCounter(item.group, vendor: vendor) }
                        .help(L("%@ · %@: %@. Клікни, щоб показати лише їх", "\(vendor.title)", "\(item.name)", "\(item.n)"))
                }
            }
            .frame(maxWidth: .infinity, minHeight: Geo.counterH, maxHeight: Geo.counterH)
        }
        .padding(Geo.housingPad)
        .frame(width: Geo.housingW, height: Geo.unitH, alignment: .top)
        .background(selected ? T.selected : Color.clear)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    var tip: String {
        let n = store.sessions.filter { $0.vendor == vendor }.count
        return (n == 0 ? L("Немає активних сесій %@", "\(vendor.title)") : L("Сесій %@: %@. Клікни, щоб розгорнути", "\(vendor.title)", "\(n)"))
            + L("\n⌘⇧K — показати / сховати панель")
    }
}
