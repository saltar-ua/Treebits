// Treebits — TreebitsApp

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

@main
enum TreebitsApp {
    @MainActor
    static func main() {
        // treebits --unregister-login: прибрати автозапуск цього застосунку (викликає uninstall.sh / install.sh)
        if CommandLine.arguments.contains("--unregister-login") {
            let was = SMAppService.mainApp.status == .enabled
            try? SMAppService.mainApp.unregister()
            print(was ? "login-was-enabled" : "login-was-disabled")
            exit(0)
        }
        // treebits --register-login: увімкнути автозапуск (install.sh, якщо він був увімкнений у старій версії)
        if CommandLine.arguments.contains("--register-login") {
            try? SMAppService.mainApp.register()
            exit(0)
        }
        migrateDefaults()
        let app = NSApplication.shared
        _ = Power.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
