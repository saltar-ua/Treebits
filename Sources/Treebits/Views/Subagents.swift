// Treebits — Subagents

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Фонові процеси під сесією чи саб-агентом; згортається
struct BgGroup: View {
    let owner: String
    let tasks: [BgTask]
    let indent: CGFloat
    @ObservedObject var ui: UIState

    var collapsed: Bool { ui.collapsedSubs.contains(Geo.bgKey(owner)) }

    var body: some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .frame(width: 10)
                    Text(L("Фонові процеси · %@", "\(tasks.count)"))
                        .font(mono(10, .medium))
                    Spacer()
                }
                .foregroundColor(T.amber.opacity(0.75))
                .padding(.leading, indent)
                .frame(height: Geo.bgToggleH)
                .contentShape(Rectangle())
                .onTapGesture {
                    let k = Geo.bgKey(owner)
                    if collapsed { ui.collapsedSubs.remove(k) } else { ui.collapsedSubs.insert(k) }
                }
                if !collapsed {
                    ForEach(Array(tasks.prefix(Geo.maxBgRows))) { t in
                        HStack(spacing: 6) {
                            Text(">_")
                                .font(mono(9, .bold))
                                .foregroundColor(T.amber.opacity(0.8))
                                .frame(width: 16, alignment: .leading)
                            Text(t.title.replacingOccurrences(of: "\n", with: " "))
                                .font(mono(10))
                                .foregroundColor(T.ink.opacity(0.7))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .help(t.command)
                            Spacer(minLength: 4)
                            TimelineView(.periodic(from: .now, by: 20)) { _ in
                                Text(formatDuration(Date().timeIntervalSince(t.startedAt)))
                                    .font(mono(10))
                                    .foregroundColor(LightState.working.color)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }
                        .padding(.leading, indent + 16)
                        .padding(.trailing, 8)
                        .frame(height: Geo.bgRowH)
                    }
                    if tasks.count > Geo.maxBgRows {
                        Text(L("і ще %@…", "\(tasks.count - Geo.maxBgRows)"))
                            .font(mono(10))
                            .foregroundColor(T.ink.opacity(0.4))
                            .padding(.leading, indent + 16)
                            .frame(height: Geo.moreH)
                    }
                }
            }
        }
    }
}

struct SubagentToggle: View {
    let label: String
    let color: Color
    let collapsed: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .frame(width: 10)
            Circle().fill(color).frame(width: 5, height: 5)
            Text(label)
                .font(mono(10.5, .medium))
            Spacer()
        }
        .foregroundColor(T.ink.opacity(0.5))
        .padding(.leading, 26)
        .frame(height: Geo.subToggleH)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
    }
}

struct SubagentRow: View {
    let agent: SubAgent
    let onTap: () -> Void
    @State private var hover = false

    var color: Color { agent.running ? LightState.working.color : LightState.idle.color.opacity(0.55) }

    /// Модель і тип саб-агента (general-purpose не показуємо)
    var badges: [String] {
        var b: [String] = []
        if let m = agent.model { b.append(m) }
        if let t = agent.type, !t.isEmpty, t != "general-purpose" { b.append(t) }
        return b
    }

    /// Для завершених: «2m 38s · 70.2k токенів · Sonnet 5.5 · implementer»
    var doneLine: String {
        var parts: [String] = []
        let dur = (agent.lastAt ?? agent.updatedAt).timeIntervalSince(agent.startedAt)
        if dur > 0 { parts.append(formatDuration(dur)) }
        if agent.tokens > 0 { parts.append(L("%@ токенів", "\(agent.tokens >= 1000 && agent.tokens < 1_000_000 ? String(format: "%.1fk", Double(agent.tokens) / 1000) : formatTokens(agent.tokens))")) }
        return (parts + badges).joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(T.ink.opacity(0.12))
                .frame(width: 1)
                .padding(.leading, 30)
            Circle().fill(color).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(agent.title)
                        .font(mono(11.5, .medium))
                        .foregroundColor(T.ink.opacity(agent.running ? 0.9 : 0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 20)) { _ in
                        Text(agent.running
                             ? formatDuration(Date().timeIntervalSince(agent.startedAt))
                             : formatAgo(agent.updatedAt))
                            .font(mono(10))
                            .foregroundColor(agent.running ? color : T.muted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                HStack(spacing: 6) {
                    if agent.running {
                        Text(agent.activity ?? L("Думає…"))
                            .font(mono(10.5))
                            .foregroundColor(T.ink.opacity(0.5))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        ForEach(badges, id: \.self) { t in
                            Text(t)
                                .font(mono(9.5, .medium))
                                .foregroundColor(T.ink.opacity(0.5))
                                .padding(.horizontal, 4)
                                .background(RoundedRectangle(cornerRadius: 3).fill(T.ink.opacity(0.08)))
                                .lineLimit(1)
                                .fixedSize()
                        }
                    } else {
                        Text(doneLine)
                            .font(mono(10.5))
                            .foregroundColor(T.ink.opacity(0.4))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
        }
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, minHeight: Geo.subRowH, maxHeight: Geo.subRowH, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(T.ink.opacity(hover ? 0.06 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(perform: onTap)
    }
}
