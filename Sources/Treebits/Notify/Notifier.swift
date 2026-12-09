// Treebits — Notifier

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let store: Store
    private let ui: UIState
    private var prev: [String: LightState] = [:]
    private var prevErr: Set<String> = []
    private var primed = false
    private var authorized = false

    init(store: Store, ui: UIState) {
        self.store = store
        self.ui = ui
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert]) { [weak self] ok, _ in self?.authorized = ok }
    }

    private struct Event {
        let session: Session
        let title: String
        let body: String
        let important: Bool
    }

    /// Перехід, що ще «відстоюється» (захист від миготіння станів)
    private struct Pending { let state: LightState; let from: LightState?; let at: Date }
    private var pendingTr: [String: Pending] = [:]
    private var lastNotified: [String: Date] = [:]           // "sid:state" → коли сповіщали
    private var ctxWarned: Set<String> = []

    /// Викликається після кожного перечитування сесій: шукає переходи станів
    func check(_ sessions: [Session]) {
        let now = Date()
        var fired: [(Session, LightState, LightState?)] = []
        var events: [Event] = []
        if primed {
            for s in sessions {
                let old = prev[s.id]
                if s.display != old {
                    if s.display == .blocked { fired.append((s, .blocked, old)); pendingTr[s.id] = nil }
                    else { pendingTr[s.id] = Pending(state: s.display, from: pendingTr[s.id]?.from ?? old, at: now) }
                }
                if let p = pendingTr[s.id] {
                    if s.display != p.state { pendingTr[s.id] = nil }
                    else if now.timeIntervalSince(p.at) >= 3 {          // стан протримався 3 с
                        if p.from != p.state { fired.append((s, p.state, p.from)) }
                        pendingTr[s.id] = nil
                    }
                }
                if s.apiError != nil && !prevErr.contains(s.id) {
                    events.append(Event(session: s, title: L("%@: запаморочення", "\(s.label)"),
                                        body: L("Сесія зупинилась через помилку API, її треба перезапустити"), important: true))
                }
                if s.contextPct >= 80 && !ctxWarned.contains(s.id) {
                    ctxWarned.insert(s.id)
                    events.append(Event(session: s, title: L("%@: контекст %@%", "\(s.label)", "\(s.contextPct)"),
                                        body: L("Контекст майже заповнений — зроби /compact"), important: false))
                } else if s.contextPct < 70 { ctxWarned.remove(s.id) }
            }
        } else {
            for s in sessions where s.contextPct >= 80 { ctxWarned.insert(s.id) }
        }
        let ids = Set(sessions.map { $0.id })
        pendingTr = pendingTr.filter { ids.contains($0.key) }
        var next: [String: LightState] = [:]
        for s in sessions { next[s.id] = s.display }
        prev = next
        prevErr = Set(sessions.filter { $0.apiError != nil }.map { $0.id })
        primed = true

        // Повтор того самого стану тієї самої сесії протягом 2 хв — без сповіщення
        for (s, st, old) in fired {
            let key = "\(s.id):\(st.rawValue)"
            if let t = lastNotified[key], now.timeIntervalSince(t) < 120 { continue }
            lastNotified[key] = now
            switch st {
            case .blocked:
                events.append(Event(session: s, title: L("%@ чекає на тебе", "\(s.label)"),
                                    body: s.question ?? L("Потрібне твоє рішення"), important: true))
            case .info:
                events.append(Event(session: s, title: L("%@: відповідь у чаті", "\(s.label)"),
                                    body: s.question ?? L("Підготував план або відповів"), important: false))
            case .done where old == .working:
                events.append(Event(session: s, title: L("%@: готово", "\(s.label)"),
                                    body: s.lastDoneTodo ?? L("Задачу виконано"), important: false))
            default:
                break
            }
        }
        lastNotified = lastNotified.filter { now.timeIntervalSince($0.value) < 600 }

        // тихі години глушать лише звуки; банери приходять беззвучно
        let soundAllowed = ui.soundOn && !ui.inQuietHours
        let list = events
        guard !list.isEmpty else { return }
        if soundAllowed {
            NSSound(named: list.contains { $0.important } ? "Funk" : "Glass")?.play()
        }
        if ui.notificationsOn && authorized {
            for e in list.prefix(3) {
                let c = UNMutableNotificationContent()
                c.title = e.title
                c.body = e.body
                c.userInfo = ["sid": e.session.id]
                c.sound = nil                                   // звуком керує перемикач «Звук»
                UNUserNotificationCenter.current().add(
                    UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }

    /// Клік по сповіщенню — перейти в термінал цієї сесії
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let sid = response.notification.request.content.userInfo["sid"] as? String
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let sid = sid,
                  let s = self.store.sessions.first(where: { $0.id == sid }) else { return }
            self.store.open(s)
        }
        completionHandler()
    }
}
