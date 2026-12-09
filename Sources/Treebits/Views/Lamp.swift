// Treebits — Lamp

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

struct LampPart {
    let state: LightState
    let count: Int
}

struct Lamp: View {
    let parts: [LampPart]          // 0 — вимкнена, 1 — один колір, 2 — навпіл
    let size: CGFloat
    var offTint: Color = .gray     // ледь помітний колір вимкненої лампи, як у справжньої лампи
    var icon: String? = nil        // напр. іконка перезапуску на сірій лампі

    var body: some View {
        let pulsing = parts.contains { $0.state == .blocked }
        let total = parts.reduce(0) { $0 + $1.count }
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !pulsing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let pulse = pulsing ? 0.7 + 0.3 * cos(t * 3.4) : 1.0
            ZStack {
                if parts.isEmpty {
                    Circle().fill(Color(white: 0.13))
                    Circle().fill(offTint.opacity(0.16))
                    Circle().stroke(T.ink.opacity(0.08), lineWidth: 1)
                } else {
                    Circle().fill(parts[0].state.color)
                        .blur(radius: size * 0.32)
                        .opacity(parts[0].state == .idle ? 0.3 : 0.85)
                    HStack(spacing: 0) {
                        ForEach(0..<parts.count, id: \.self) { i in
                            Rectangle().fill(parts[i].state.color)
                        }
                    }
                    .clipShape(Circle())
                    Circle().fill(
                        RadialGradient(colors: [T.ink.opacity(0.45), .clear],
                                       center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.5)
                    )
                    if let icon = icon {
                        Image(systemName: icon)
                            .font(.system(size: size * 0.5, weight: .bold))
                            .foregroundColor(Color.black.opacity(0.75))
                    } else if total > 1 {
                        Text("\(total)")
                            .font(.system(size: size * 0.5, weight: .heavy, design: .rounded))
                            .foregroundColor(Color.black.opacity(0.7))
                    }
                }
            }
            .frame(width: size, height: size)
            .opacity(pulse)
        }
    }
}

struct TrafficLight: View {
    @ObservedObject var store: Store
    var vertical = true
    var lamp: CGFloat? = nil
    var spacing: CGFloat? = nil

    func parts(_ states: [LightState]) -> [LampPart] {
        states.map { LampPart(state: $0, count: store.count($0)) }.filter { $0.count > 0 }
    }

    var bottom: [LampPart] {
        let idle = store.count(.idle)
        if idle > 0 { return [LampPart(state: .idle, count: idle)] }
        return store.sessions.isEmpty ? [LampPart(state: .idle, count: 0)] : []
    }

    var body: some View {
        if vertical {
            VStack(spacing: spacing ?? 8) { lamps }
        } else {
            HStack(spacing: spacing ?? 8) { lamps }
        }
    }

    @ViewBuilder var lamps: some View {
        let lamp = self.lamp ?? Geo.lamp
        Lamp(parts: parts([.working, .done]), size: lamp, offTint: LightState.working.color)
        Lamp(parts: parts([.blocked, .info]), size: lamp, offTint: LightState.info.color)
        Lamp(parts: bottom, size: lamp, offTint: .white,
             icon: store.hasErrors ? "arrow.clockwise" : nil)
    }
}
