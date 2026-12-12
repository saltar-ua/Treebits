// Treebits — Theme

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: opacity)
    }
}

enum StyleKind: String, CaseIterable {
    // у такому порядку стоять у списку; "native" — стиль Treebits
    case native, asgard, cyber, matrix
    var title: String {
        switch self {
        case .asgard: return L("Асгард")
        case .cyber: return L("Кіберпанк")
        case .matrix: return L("Матриця")
        case .native: return "Treebits"          // назва не перекладається
        }
    }
}

enum NativeMode: String, CaseIterable {
    case light, dark, system
    var title: String {
        switch self {
        case .light: return L("Світла")
        case .dark: return L("Темна")
        case .system: return L("Системна")
        }
    }
}

/// Оформлення: лише «хром» (тло, лінії, шрифти, кути). Кольори станів однакові в усіх стилях.
struct Theme {
    var kind: StyleKind
    var dark = true
    var accent: Color
    var accent2: Color
    var bg: Color             // корпус
    var panel: Color          // панель
    var screen: Color         // рамка матриці
    var cell: Color           // рядок сесії
    var cellHover: Color
    var line: Color
    var line2: Color
    var text: Color
    var dim: Color
    var muted: Color
    var ledOff: Color
    var ink: Color            // основа для напівпрозорих відтінків тексту
    var onAccent: Color
    var selected: Color       // підсвічений корпус

    var mono: Bool { kind != .native }
    var asgard: Bool { kind == .asgard }
    var upper: Bool { kind != .native }
    var squareDots: Bool { kind == .cyber || kind == .matrix }

    /// «Асгард»: камінь, золото, руни
    static let asgard = Theme(kind: .asgard, accent: Color(hex: 0xd4a24c), accent2: Color(hex: 0xf2c76e),
        bg: Color(hex: 0x1a150e), panel: Color(hex: 0x1a150e), screen: Color(hex: 0x0a0805), cell: Color(hex: 0x1d1710),
        cellHover: Color(hex: 0x271f14), line: Color(hex: 0x3a2d18), line2: Color(hex: 0x5a4526), text: Color(hex: 0xf1e6cc),
        dim: Color(hex: 0xb8a888), muted: Color(hex: 0x8a7a5c), ledOff: Color(hex: 0x2a2216), ink: Color(hex: 0xf1e6cc),
        onAccent: Color(hex: 0x1a120a), selected: Color(hex: 0x241d13))
    static let gold = Color(hex: 0xf2c76e)
    /// Біфрьост: приглушена веселка під заголовками
    static let bifrost: [Color] = [0xb8544a, 0xc98a42, 0xc9b84a, 0x5f9e6a, 0x4f7fb0, 0x7b5ea8].map { Color(hex: $0) }
    static let cyber = Theme(kind: .cyber, accent: Color(hex: 0xff2bd6), accent2: Color(hex: 0x00f0ff),
        bg: Color(hex: 0x0d0a1a), panel: Color(hex: 0x0d0a1a), screen: Color(hex: 0x07050f), cell: Color(hex: 0x150f26),
        cellHover: Color(hex: 0x1f1638), line: Color(hex: 0x3a1f5c), line2: Color(hex: 0x3a1f5c), text: Color(hex: 0xf0e9ff),
        dim: Color(hex: 0x9d8cc4), muted: Color(hex: 0x8577ad), ledOff: Color(hex: 0x1d1636), ink: Color(hex: 0xf0e9ff),
        onAccent: .black, selected: Color(hex: 0x1a1330))
    static let matrix = Theme(kind: .matrix, accent: Color(hex: 0x00ff41), accent2: Color(hex: 0x00ff41),
        bg: .black, panel: .black, screen: .black, cell: Color(hex: 0x03140a),
        cellHover: Color(hex: 0x06240f), line: Color(hex: 0x0b3d18), line2: Color(hex: 0x0b3d18), text: Color(hex: 0xb8ffc8),
        dim: Color(hex: 0x4fae66), muted: Color(hex: 0x3d8a50), ledOff: Color(hex: 0x04100a), ink: Color(hex: 0xb8ffc8),
        onAccent: .black, selected: Color(hex: 0x03140a))
    static let nativeLight = Theme(kind: .native, dark: false, accent: Color(hex: 0x007aff), accent2: Color(hex: 0x007aff),
        bg: Color(hex: 0xf5f5f7), panel: Color(hex: 0xf2f2f7), screen: .black, cell: .white,
        cellHover: Color(hex: 0xe8e8ed), line: Color(hex: 0xd1d1d6), line2: Color(hex: 0xd1d1d6), text: Color(hex: 0x1d1d1f),
        dim: Color(hex: 0x3c3c43), muted: Color(hex: 0x8e8e93), ledOff: Color(hex: 0x1b1b19), ink: .black, onAccent: .white,
        selected: Color(hex: 0xe5e5ea))
    static let nativeDark = Theme(kind: .native, dark: true, accent: Color(hex: 0x0a84ff), accent2: Color(hex: 0x0a84ff),
        bg: Color(hex: 0x1e1e20), panel: Color(hex: 0x2c2c2e), screen: .black, cell: Color(hex: 0x3a3a3c),
        cellHover: Color(hex: 0x48484a), line: Color(hex: 0x48484a), line2: Color(hex: 0x545458), text: Color(hex: 0xf5f5f7),
        dim: Color(hex: 0xd1d1d6), muted: Color(hex: 0x98989f), ledOff: Color(hex: 0x1b1b19), ink: .white, onAccent: .white,
        selected: Color(hex: 0x2c2c2e))

    static func make(_ k: StyleKind, _ mode: NativeMode) -> Theme {
        switch k {
        case .asgard: return .asgard
        case .cyber: return .cyber
        case .matrix: return .matrix
        case .native:
            let dark: Bool
            switch mode {
            case .light: dark = false
            case .dark: dark = true
            case .system: dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            }
            return dark ? .nativeDark : .nativeLight
        }
    }

    static var current = Theme.asgard
}

/// Поточні кольори оформлення (див. Theme)
enum T {
    static var th: Theme { Theme.current }
    static var amber: Color { th.accent }
    static var accent2: Color { th.accent2 }
    static var bg: Color { th.bg }
    static var panel: Color { th.panel }
    static var screen: Color { th.screen }
    static var cell: Color { th.cell }
    static var cellHover: Color { th.cellHover }
    static var line: Color { th.line }
    static var line2: Color { th.line2 }
    static var text: Color { th.text }
    static var dim: Color { th.dim }
    static var muted: Color { th.muted }
    static let orange = Color(hex: 0xff8a3d)
    static var ledOff: Color { th.ledOff }
    static var ink: Color { th.ink }
    static var onAccent: Color { th.onAccent }
    static var selected: Color { th.selected }
    static let magenta = Color(hex: 0xff2bd6)
    static let cyan = Color(hex: 0x00f0ff)
    static let violet = Color(hex: 0x7a3cff)
}

func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    Theme.current.mono ? .system(size: size, weight: weight, design: .monospaced) : .system(size: size + 0.5, weight: weight)
}

/// Заголовки: у «Асгарді» — шрифт із засічками, капітель; в інших стилях — як mono()
func titleFont(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
    Theme.current.asgard ? .system(size: size + 1, weight: .semibold, design: .serif).smallCaps() : mono(size, weight)
}

/// Тонка веселкова лінія Біфрьосту («Асгард»)
struct BifrostLine: View {
    var height: CGFloat = 2
    var body: some View {
        LinearGradient(colors: Theme.bifrost, startPoint: .leading, endPoint: .trailing)
            .frame(height: height).opacity(0.85)
    }
}

/// Рядок рун старшого футарку («Асгард»)
struct RuneStrip: View {
    let text: String
    var size: CGFloat = 7
    var color = Color(hex: 0x8a6a34)
    var body: some View {
        Text(text).font(.system(size: size)).tracking(size * 0.6).foregroundColor(color).lineLimit(1).fixedSize()
    }
}

/// Підписи: великими літерами в моноширинних стилях, як у реченні — у «Дефолтному»
func up(_ s: String) -> String {
    if Theme.current.upper { return s.uppercased() }
    let l = s.lowercased()
    return l.prefix(1).uppercased() + l.dropFirst()
}

/// Форма корпусу й панелі: прямокутник, зрізані кути (кіберпанк) або заокруглення (дефолтний)
struct ChamferShape: Shape {
    var cut: CGFloat = 10
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + cut, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cut))
        p.addLine(to: CGPoint(x: r.maxX - cut, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + cut))
        p.closeSubpath()
        return p
    }
}

func chromeShape(radius: CGFloat = 12) -> AnyShape {
    switch Theme.current.kind {
    case .cyber: return AnyShape(ChamferShape(cut: 10))
    case .asgard: return AnyShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    case .native: return AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    default: return AnyShape(Rectangle())
    }
}

/// Тло корпусу / панелі в поточному стилі
struct ChromeBackground: View {
    var fill: Color
    var glow: Bool = false
    @State private var pulse = false

    var body: some View {
        let shape = chromeShape()
        ZStack {
            shape.fill(fill)
            switch Theme.current.kind {
            case .cyber:
                if glow {                               // неонове сяйво, що повільно «дихає» (всередині — вікно обрізає зовнішнє)
                    shape.stroke(T.magenta, lineWidth: 6)
                        .blur(radius: 6)
                        .opacity(pulse ? 0.75 : 0.3)
                        .clipShape(shape)
                        .onAppear { withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { pulse = true } }
                }
                shape.stroke(LinearGradient(colors: [T.magenta, T.violet, T.cyan], startPoint: .topLeading, endPoint: .bottomTrailing),
                             lineWidth: 1)
            case .matrix:
                shape.stroke(T.line, lineWidth: 1)
            case .asgard:                               // камінь, внутрішнє золоте сяйво, дві рамки
                shape.fill(LinearGradient(colors: [Color(hex: 0x1f1a12), Color(hex: 0x0f0c08)], startPoint: .top, endPoint: .bottom))
                shape.stroke(T.amber, lineWidth: 5).blur(radius: 5).opacity(0.28).clipShape(shape)
                shape.stroke(T.amber, lineWidth: 1)
                RoundedRectangle(cornerRadius: 3, style: .continuous).inset(by: 3).stroke(Color(hex: 0x5a4526), lineWidth: 1)
            default:
                shape.stroke(T.line, lineWidth: 1)
            }
        }
    }
}

extension LightState {
    /// Колір тексту стану в рядку сесії
    var boardColor: Color {
        switch self {
        case .blocked: return Color(hex: 0xff6a5c)
        case .info: return Color(hex: 0xffb000)
        case .working: return Color(hex: 0x7ab8ff)
        case .done: return Color(hex: 0x5be08f)
        case .idle: return Color(hex: 0xa8a296)
        case .cloud: return Color(hex: 0xb9a3ff)
        case .paused: return Color(hex: 0x9db4d6)
        }
    }
}
