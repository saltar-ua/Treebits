// Treebits — Format

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

let isoFormatter: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()

func formatTokens(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 1_000 { return "\(n / 1_000)k" }
    return "\(n)"
}

/// "claude-opus-5-5-20260101" → "Opus 5.5", "claude-3-5-sonnet-20241022" → "Sonnet 3.5"
func shortModel(_ raw: String?) -> String? {
    guard let raw = raw, !raw.isEmpty, !raw.hasPrefix("<") else { return nil }
    let base = raw.components(separatedBy: "[").first ?? raw            // "claude-opus-4-6[1m]"
    let parts = base.lowercased().split(separator: "-").map(String.init).filter { $0 != "claude" }
    guard let family = parts.first(where: { $0.allSatisfy { $0.isLetter } }) else { return raw }
    let version = parts.filter { $0.count <= 2 && $0.allSatisfy { $0.isNumber } }.joined(separator: ".")
    let name = family.prefix(1).uppercased() + family.dropFirst()
    let suffix = raw.contains("[1m]") ? " 1M" : ""
    return (version.isEmpty ? name : "\(name) \(version)") + suffix
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

func formatDuration(_ t: TimeInterval) -> String {
    let m = Int(t) / 60
    if m < 1 { return L("<1 хв") }
    if m < 60 { return L("%@ хв", "\(m)") }
    let h = m / 60
    return m % 60 == 0 ? L("%@ год", "\(h)") : L("%@ год %@ хв", "\(h)", "\(m % 60)")
}

/// Для живих сигналів: «4 с тому» з точністю до секунди в першу хвилину, далі — як formatAgo
func formatSince(_ d: Date) -> String {
    let t = max(0, Date().timeIntervalSince(d))
    return t < 60 ? L("%@ с тому", "\(Int(t))") : formatDuration(t) + L(" тому")
}

func formatAgo(_ d: Date) -> String {
    let t = Date().timeIntervalSince(d)
    return t < 60 ? L("щойно") : formatDuration(t) + L(" тому")
}
