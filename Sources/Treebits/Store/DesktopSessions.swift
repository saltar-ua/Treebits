// Treebits — DesktopSessions

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Записи сесій Claude Desktop: чи керує сесією хмара, чи вона архівована, коли прийшло останнє доручення
final class DesktopSessions {
    struct Record { let archived: Bool; let awaitingPerson: Bool; let lastUserFrame: Date?; let remote: Bool }
    private var stamp = Date.distantPast
    private var byCli: [String: Record] = [:]
    private let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")

    func record(cliSessionId id: String) -> Record? {
        refresh()
        return byCli[id]
    }

    private func refresh() {
        guard Date().timeIntervalSince(stamp) > 10 else { return }
        stamp = Date()
        var out: [String: Record] = [:]
        let fm = FileManager.default
        for a in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            for b in (try? fm.contentsOfDirectory(at: a, includingPropertiesForKeys: nil)) ?? [] {
                for f in (try? fm.contentsOfDirectory(at: b, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
                where f.lastPathComponent.hasPrefix("local_") && f.pathExtension == "json" {
                    // давні записи не цікаві
                    if let m = fileMTime(f.path), Date().timeIntervalSince(m) > 24 * 3600 { continue }
                    guard let data = try? Data(contentsOf: f),
                          let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                          let cli = d["cliSessionId"] as? String else { continue }
                    out[cli] = Record(
                        archived: d["isArchived"] as? Bool ?? false,
                        awaitingPerson: d["interruptedAwaitingPerson"] != nil && !(d["interruptedAwaitingPerson"] is NSNull),
                        lastUserFrame: (d["latestUserFrameAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) },
                        remote: (d["steeredByRemoteClient"] as? Bool) == true || d["remoteControlSpawn"] != nil)
                }
            }
        }
        byCli = out
    }
}
