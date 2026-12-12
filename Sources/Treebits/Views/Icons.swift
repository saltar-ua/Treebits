// Treebits — Icons

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Значок налаштувань у поточному стилі
struct SettingsIcon: View {
    let active: Bool
    var size: CGFloat = 17
    var body: some View {
        switch Theme.current.kind {
        case .asgard: HornIcon(color: active ? T.onAccent : Theme.gold)
        case .cyber: ChipIcon(active: active)
        case .matrix: CRTIcon(color: active ? .black : T.amber)
        case .native:
            Image(systemName: "gearshape.fill")
                .font(.system(size: size, weight: .medium))
                .foregroundColor(active ? .white : T.muted)
        }
    }
}

/// «Кіберпанк»: неоновий мікрочип
struct ChipIcon: View {
    let active: Bool
    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width, size.height) / 40
            ctx.scaleBy(x: k, y: k)
            let col = active ? Color.black : T.cyan
            ctx.stroke(Path(CGRect(x: 11, y: 11, width: 18, height: 18)), with: .color(col), lineWidth: 2.2)
            ctx.fill(Path(CGRect(x: 16, y: 16, width: 8, height: 8)), with: .color(active ? .black : T.magenta))
            for i in 0..<3 {
                let o = CGFloat(14 + i * 6)
                for (a, b) in [(CGPoint(x: o, y: 5), CGPoint(x: o, y: 11)), (CGPoint(x: o, y: 29), CGPoint(x: o, y: 35)),
                               (CGPoint(x: 5, y: o), CGPoint(x: 11, y: o)), (CGPoint(x: 29, y: o), CGPoint(x: 35, y: o))] {
                    var p = Path(); p.move(to: a); p.addLine(to: b)
                    ctx.stroke(p, with: .color(col), lineWidth: 2)
                }
            }
        }
        .shadow(color: active ? .clear : T.cyan.opacity(0.8), radius: 3)
    }
}

/// «Матриця»: старий монітор з блимаючим курсором
struct CRTIcon: View {
    let color: Color
    var body: some View {
        Ticker(0.5) { tl in
            let blink = Int(tl.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Canvas { ctx, size in
                let k = min(size.width, size.height) / 40
                ctx.scaleBy(x: k, y: k)
                ctx.stroke(Path(roundedRect: CGRect(x: 6, y: 6, width: 28, height: 21), cornerRadius: 3), with: .color(color), lineWidth: 2.2)
                ctx.fill(Path(CGRect(x: 17, y: 27, width: 6, height: 5)), with: .color(color))
                ctx.fill(Path(CGRect(x: 11, y: 32, width: 18, height: 2.5)), with: .color(color))
                var prompt = Path(); prompt.move(to: CGPoint(x: 11, y: 12)); prompt.addLine(to: CGPoint(x: 14, y: 15))
                prompt.addLine(to: CGPoint(x: 11, y: 18))
                ctx.stroke(prompt, with: .color(color), lineWidth: 1.6)
                if blink { ctx.fill(Path(CGRect(x: 16, y: 16, width: 6, height: 2.5)), with: .color(color)) }
            }
        }
        .shadow(color: color.opacity(0.6), radius: 2)
    }
}

/// «Кіберпанк»: мітка під назвою агента; блимає червоним, коли є питання
struct CyberTag: View {
    let alert: Bool
    var body: some View {
        Ticker(0.5) { tl in
            let on = Int(tl.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Text(alert ? "SV-01//ALERT" : "SV-01//NODE")
                .font(.system(size: 6.5, weight: .bold, design: .monospaced))
                .minimumScaleFactor(0.6)
                .foregroundColor(alert ? Color(hex: 0xff4d3d) : T.cyan)
                .opacity(alert && !on ? 0.25 : 1)
                .shadow(color: alert ? Color(hex: 0xff4d3d) : .clear, radius: alert ? 3 : 0)
                .lineLimit(1)
        }
    }
}

/// Гайковий ключ під 45°: голова з вирізаним зівом, ручка з отвором. Геометрія в полі 40×40.
/// «Асгард»: золотий ріг Гьяллархорн (векторний): вигнутий конус, розтруб з ободом, кільця-оздоби
struct HornIcon: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width, size.height) / 40
            ctx.scaleBy(x: k, y: k)
            // осьова дуга від мундштука (зліва внизу) до розтруба (справа вгорі)
            func axis(_ t: CGFloat) -> CGPoint {
                let a = CGPoint(x: 6, y: 30), c = CGPoint(x: 14, y: 8), b = CGPoint(x: 32, y: 12)
                let u = 1 - t
                return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
            }
            func normal(_ t: CGFloat) -> CGPoint {
                let p = axis(max(0, t - 0.01)), q = axis(min(1, t + 0.01))
                let dx = q.x - p.x, dy = q.y - p.y, l = max(0.001, (dx * dx + dy * dy).squareRoot())
                return CGPoint(x: -dy / l, y: dx / l)
            }
            func half(_ t: CGFloat) -> CGFloat { 1.2 + 6.3 * t * t }
            var horn = Path()
            let n = 24
            for i in 0...n {
                let t = CGFloat(i) / CGFloat(n), p = axis(t), m = normal(t), h = half(t)
                let pt = CGPoint(x: p.x + m.x * h, y: p.y + m.y * h)
                if i == 0 { horn.move(to: pt) } else { horn.addLine(to: pt) }
            }
            for i in stride(from: n, through: 0, by: -1) {
                let t = CGFloat(i) / CGFloat(n), p = axis(t), m = normal(t), h = half(t)
                horn.addLine(to: CGPoint(x: p.x - m.x * h, y: p.y - m.y * h))
            }
            horn.closeSubpath()
            ctx.fill(horn, with: .color(color))
            // кільця-оздоби і обід розтруба — темнішими лініями поперек
            for t in [0.38, 0.62, 0.97] as [CGFloat] {
                let p = axis(t), m = normal(t), h = half(t) + 0.6
                var ring = Path()
                ring.move(to: CGPoint(x: p.x + m.x * h, y: p.y + m.y * h))
                ring.addLine(to: CGPoint(x: p.x - m.x * h, y: p.y - m.y * h))
                ctx.stroke(ring, with: .color(Color(hex: 0x5a4526)), lineWidth: t > 0.9 ? 2.2 : 1.4)
            }
        }
    }
}

struct WrenchIcon: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width, size.height) / 40
            ctx.scaleBy(x: k, y: k)
            ctx.fill(Path(ellipseIn: CGRect(x: 29 - 7.5, y: 11 - 7.5, width: 15, height: 15)), with: .color(color))
            var handle = Path()
            handle.move(to: CGPoint(x: 9, y: 31))
            handle.addLine(to: CGPoint(x: 27, y: 13))
            ctx.stroke(handle, with: .color(color), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
            ctx.blendMode = .destinationOut                     // зів і отвір — прозорі, видно тло кнопки
            let jaw = Path(CGRect(x: -2.75, y: -6, width: 5.5, height: 12))
                .applying(CGAffineTransform(rotationAngle: .pi / 4).concatenating(CGAffineTransform(translationX: 33, y: 7)))
            ctx.fill(jaw, with: .color(.black))
            ctx.fill(Path(ellipseIn: CGRect(x: 9 - 1.6, y: 31 - 1.6, width: 3.2, height: 3.2)), with: .color(.black))
        }
        .compositingGroup()
    }
}
