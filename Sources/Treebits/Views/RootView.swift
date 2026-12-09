// Treebits — RootView

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

struct RootView: View {
    @ObservedObject var store: Store
    @ObservedObject var ui: UIState

    var body: some View {
        // Позиції рахує AppDelegate.applyFrame: стовпчик стоїть на місці, панель — біля вибраного корпусу
        // Стовпчик притиснутий до кута вікна з боку краю екрана, тож при зміні розміру вікна не зсувається
        let corner = Alignment(horizontal: ui.panelLeft ? .trailing : .leading, vertical: ui.alignTop ? .top : .bottom)
        ZStack(alignment: corner) {
            HousingStack(store: store, ui: ui)
                .overlay {
                    if let c = ui.flashColor {
                        chromeShape().stroke(c, lineWidth: 2).shadow(color: c.opacity(0.8), radius: 4)
                    }
                }
                .offset(x: 0, y: ui.stackOrigin.y)
            if ui.windowOpen {
                panel
                    .offset(x: ui.panelLeft ? -Geo.housingW : Geo.housingW, y: ui.panelOrigin.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner)
        .transaction { $0.animation = nil }
        .id(ui.themeKey + ui.lang)
        .environment(\.colorScheme, Theme.current.dark ? .dark : .light)
    }

    /// Видимість панелі — лише прозорість і невеликий зсув від корпусу.
    /// Сесії ↔ налаштування міняються миттєво разом із розміром вікна, без накладання.
    @ViewBuilder var panel: some View {
        Group {
            if ui.showSettings {
                SettingsView(ui: ui)
            } else {
                ExpandedView(store: store, ui: ui)
            }
        }
        .transaction { $0.animation = nil }
        .opacity(ui.panelShown ? 1 : 0)
        .offset(x: ui.panelShown ? 0 : (ui.panelLeft ? 16 : -16))
        .animation(.easeOut(duration: 0.18), value: ui.panelShown)
        .allowsHitTesting(ui.panelShown)
    }
}
