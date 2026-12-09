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
        }
    }
}
