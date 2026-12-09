// Treebits — Power

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Енергозбереження: анімації стають на паузу, коли екран спить чи заблокований,
/// і сповільнюються в режимі економії енергії. Пам'ятає час пробудження Mac.
final class Power: ObservableObject {
    static let shared = Power()
    @Published private(set) var paused = false
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private(set) var lastWake = Date.distantPast
    private var screenAsleep = false, locked = false

    private init() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screenAsleep = true; self?.update() }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.screenAsleep = false; self?.update() }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.lastWake = Date() }
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = true; self?.update() }
        dc.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = false; self?.update() }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
    }
    private func update() { paused = screenAsleep || locked }
}

/// TimelineView, що зважає на енергозбереження
struct Tick { let date: Date }

struct Ticker<Content: View>: View {
    let interval: Double
    let content: (Tick) -> Content
    @ObservedObject private var power = Power.shared
    init(_ interval: Double, @ViewBuilder content: @escaping (Tick) -> Content) {
        self.interval = interval; self.content = content
    }
    var body: some View {
        TimelineView(.animation(minimumInterval: power.lowPower ? interval * 2 : interval, paused: power.paused)) { ctx in
            content(Tick(date: ctx.date))
        }
    }
}
