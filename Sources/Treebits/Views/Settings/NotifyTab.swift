// Treebits — вкладка «Сповіщення»

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement


extension SettingsView {
    var notifyTab: some View {
        VStack(spacing: 0) {
            toggleRow(L("СПОВІЩЕННЯ"), hint: L("банер macOS"), on: ui.notificationsOn) { ui.notificationsOn = $0 }
            toggleRow(L("ЗВУК"), hint: L("сигнал при зміні стану"), on: ui.soundOn) { ui.soundOn = $0 }
            Group {
                toggleRow(L("ТИХІ ГОДИНИ"), hint: L("без звуків уночі"), on: ui.quietOn) { ui.quietOn = $0 }
                quietRangeRow
                    .opacity(ui.quietOn ? 1 : 0.4)
                    .allowsHitTesting(ui.quietOn)
            }
            .opacity(ui.soundOn ? 1 : 0.4)
            .allowsHitTesting(ui.soundOn)
        }
    }
}
