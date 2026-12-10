// Treebits — Subagents

import AppKit
import SwiftUI
import UniformTypeIdentifiers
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
                        BgRow(task: t, indent: indent)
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

/// Рядок фонового процесу: назва, час роботи або результат, останній рядок виводу.
/// Клік відкриває файл виводу в текстовому редакторі за замовчуванням.
struct BgRow: View {
    let task: BgTask
    let indent: CGFloat
    @State private var hover = false

    var mark: (String, Color) {
        guard let e = task.end else { return (">_", T.amber.opacity(0.8)) }
        return e.ok ? ("✓", LightState.done.color) : ("✗", LightState.blocked.color)
    }

    /// «exit 1 · 2 хв тому», «зупинено · щойно»
    func result(_ e: BgEnd) -> String {
        let what: String
        if let c = e.exitCode, !(e.ok && c == 0) { what = "exit \(c)" }
        else if e.ok { what = L("готово") }
        else if e.status == "killed" || e.status == "stopped" { what = L("зупинено") }
        else { what = L("помилка") }
        return what + " · " + formatAgo(e.at ?? Date())
    }

    var help: String {
        [task.command, task.outputPath].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(mark.0)
                    .font(mono(9, .bold))
                    .foregroundColor(mark.1)
                    .frame(width: 16, alignment: .leading)
                Text(task.title.replacingOccurrences(of: "\n", with: " "))
                    .font(mono(10))
                    .foregroundColor(T.ink.opacity(task.end == nil ? 0.7 : 0.45))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    Text(task.end.map(result) ?? formatDuration(Date().timeIntervalSince(task.startedAt)))
                        .font(mono(10))
                        .foregroundColor(task.end == nil ? LightState.working.color : mark.1.opacity(0.85))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(height: Geo.bgRowH)
            if let line = task.lastLine {
                Text(line)
                    .font(mono(9.5))
                    .foregroundColor(T.ink.opacity(0.4))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .padding(.leading, 22)
                    .frame(height: Geo.bgLineH, alignment: .top)
            }
        }
        .padding(.leading, indent + 16)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Geo.bgRowHeight(task))
        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(T.ink.opacity(hover && task.outputPath != nil ? 0.06 : 0)))
        .contentShape(Rectangle())
        .help(help)
        .onHover { hover = $0 }
        .onTapGesture { openOutput(task.outputPath) }
    }
}

/// Відкриває файл виводу фонового процесу в редакторі звичайного тексту за замовчуванням
func openOutput(_ path: String?) {
    guard let p = path, FileManager.default.fileExists(atPath: p) else { return }
    let url = URL(fileURLWithPath: p)
    if let app = NSWorkspace.shared.urlForApplication(toOpen: .plainText) {
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    } else {
        NSWorkspace.shared.activateFileViewerSelecting([url])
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
