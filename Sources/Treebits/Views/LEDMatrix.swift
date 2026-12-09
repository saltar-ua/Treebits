// Treebits — LEDMatrix

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// LED-матриця з анімованим персонажем
struct LEDMatrix: View {
    let mood: Mood
    let dot: CGFloat
    var vendor: Vendor = .claude

    var body: some View {
        let side = 14 * dot + 13 * Geo.dotGap
        Ticker(0.38) { ctx in
            let frame = Int(ctx.date.timeIntervalSinceReferenceDate / 0.38)
            let g = Sprite.grid(mood, frame, vendor: vendor)
            let style = Theme.current.kind
            let square = Theme.current.squareDots
            // «Кіберпанк»: час від часу один ряд зсувається (частіше, коли персонаж розгублений)
            let glitchRow: Int? = style == .cyber && frame % (mood == .confused ? 2 : 5) == 0 ? (frame * 5) % 14 : nil
            Canvas { c, size in
                func shape(_ r: CGRect) -> Path { square ? Path(r) : Path(ellipseIn: r) }
                for r in 0..<14 {
                    let dx: CGFloat = r == glitchRow ? (frame % 2 == 0 ? 1 : -1) : 0
                    for col in 0..<14 {
                        var rect = CGRect(x: CGFloat(col) * (dot + Geo.dotGap), y: CGFloat(r) * (dot + Geo.dotGap),
                                          width: dot, height: dot)
                        let v = g[r][col]
                        if v == 0 {
                            c.fill(shape(rect), with: .color(T.ledOff))
                            continue
                        }
                        let color: Color
                        switch v {
                        case 2: color = mood.accent
                        case 3: color = T.magenta
                        case 4: color = Color(hex: 0x8a1673)
                        case 5: color = Color(hex: 0x1f7a3a)
                        case 6: color = Color(hex: 0x0f4020)
                        case 7, 8: color = Color(hex: 0x082a14)
                        case 9:                            // чорне скло окулярів з ледь помітним відблиском краю
                            c.fill(shape(rect.insetBy(dx: -0.5, dy: -0.5)), with: .color(.black))
                            c.stroke(shape(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(Color(hex: 0x3a3a3a)), lineWidth: 0.8)
                            continue
                        case 10: color = .white
                        case 11: color = Color(hex: 0xa98bff)   // крапка, що біжить по хмарці
                        case 12: color = Mood.denDim
                        case 13: color = Theme.gold            // золотий обруч шолома «Асгарду»
                        case 14: color = Color(hex: 0xefe3c2)  // роги шолома (кістяні)
                        default: color = mood.color
                        }
                        rect.origin.x += dx
                        if dx != 0 {
                            c.fill(shape(rect.offsetBy(dx: -dx * 1.5, dy: 0)), with: .color(T.magenta.opacity(0.7)))
                            c.fill(shape(rect.offsetBy(dx: dx * 2, dy: 0)), with: .color(T.cyan.opacity(0.45)))
                        }
                        if v < 5 || v == 10 {
                            c.fill(shape(rect.insetBy(dx: -1, dy: -1)), with: .color(color.opacity(0.35)))
                        }
                        c.fill(shape(rect), with: .color(color))
                    }
                }
                if style == .cyber {                       // рядки розгортки
                    var y: CGFloat = 0
                    while y < size.height { c.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.35))); y += 3 }
                }
            }
            .frame(width: side, height: side)
        }
        .frame(width: side, height: side)
    }
}
