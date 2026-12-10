// Treebits — вкладка «Вигляд»

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement


extension SettingsView {
    var lookTab: some View {
        VStack(spacing: 0) {
            dropdownRow(L("СТИЛЬ"), id: "style", value: ui.style.title,
                        items: StyleKind.allCases.map { k in (k.title, ui.style == k, { ui.style = k }) })
                .zIndex(2)
            dropdownRow(L("ТЕМА"), id: "mode", value: ui.style == .native ? ui.nativeMode.title : "—",
                        items: NativeMode.allCases.map { m in (m.title, ui.nativeMode == m, { ui.nativeMode = m }) })
                .opacity(ui.style == .native ? 1 : 0.4)
                .allowsHitTesting(ui.style == .native)
                .help(L("Тема є лише в стилі Treebits"))
                .zIndex(1)
            modeRow
            choiceRow(L("РОЗМІР"), [("S", 24.0), ("M", 34.0), ("L", 46.0)].map { item -> (String, Bool, () -> Void) in
                (item.0, abs(Double(ui.lamp) - item.1) < 0.5, { ui.setSize?(CGFloat(item.1)); return })
            })
            choiceRow(L("КРАЙ"), [(L("Л"), DockEdge.left), (L("П"), .right), (L("В"), .top), (L("Н"), .bottom)].map { item -> (String, Bool, () -> Void) in
                (item.0, ui.edge == item.1, { ui.setEdge?(item.1); return })
            })
            screenRow
        }
    }
}

extension SettingsView {
    /// Назва монітора для списку: коротка, щоб влізла в поле
    func shortScreenName(_ name: String) -> String {
        name.count > 15 ? String(name.prefix(14)) + "…" : name
    }

    /// Монітор, на якому стоїть корпус. Відключений вибраний показуємо з позначкою.
    var screenRow: some View {
        let current = ui.screens.first { $0.id == ui.screenID }
        let value: String
        if ui.screenID == nil { value = L("Основний") }
        else if let c = current { value = shortScreenName(c.name) }
        else { value = L("%@ (немає)", shortScreenName(ui.screenName ?? "?")) }
        let items: [(String, Bool, () -> Void)] = [(L("Основний"), ui.screenID == nil, { ui.setScreen?(nil); return })]
            + ui.screens.map { c in (shortScreenName(c.name), c.id == ui.screenID, { ui.setScreen?(c.id); return }) }
        return dropdownRow(L("МОНІТОР"), id: "screen", value: value, items: items)
            .help(L("Можна й перетягнути корпус на інший монітор"))
            .zIndex(0)
    }
}
