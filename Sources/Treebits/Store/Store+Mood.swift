// Treebits — Store+Mood

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

extension Store {
    /// Що показує персонаж агента: найважливіший стан серед його сесій
    func mood(_ v: Vendor) -> Mood {
        if count(.blocked, v) > 0 { return .confused }
        if sessions.contains(where: { $0.vendor == v && $0.apiError != nil }) { return .dizzy }
        if count(.info, v) > 0 { return .waving }
        if count(.done, v) > 0 { return .happy }
        if count(.working, v) > 0 { return .working }
        if onlyCloud(v) { return .cloud }
        return .sleeping
    }
}
