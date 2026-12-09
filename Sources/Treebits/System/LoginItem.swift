// Treebits — LoginItem

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Прибирає ключі, що лишились від ранніх збірок
func migrateDefaults() {
    UserDefaults.standard.removeObject(forKey: "soundMode")
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
    }
}
