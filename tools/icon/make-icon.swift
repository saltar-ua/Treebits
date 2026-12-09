// Малює іконку Treebits у Resources/AppIcon.iconset усіх розмірів і docs/icon.png (1024).
// Дерево з піксельних світлодіодів: обведена крона, гілки-агенти з вогниками станів.
// Запуск з кореня проєкту: swift tools/icon/make-icon.swift
import AppKit
import CoreGraphics

/// Гілки й стовбур: x — гілка, літери — вогники (R червоний, B синій, G зелений, Y жовтий, V фіолетовий)
let mask = [
    "................",                                 // порожній ряд зверху: дерево по центру по вертикалі
    "..R..........B..",
    "...x........x...",
    "....x..G...x....",
    ".....x..x.x.....",
    "..Y...x.xx......",
    "...x...xx...V...",
    "....x..xx..x....",
    ".....x.xx.x.....",
    "......xxxx......",
    ".......xx.......",
    ".......xx.......",
    "......xxxx......",
    ".....xx..xx.....",
    "....x......x....",
    "................",
]
let lights: [Character: UInt32] = ["x": 0xcfd6e0, "R": 0xff4d3d, "B": 0x5aa9ff, "G": 0x5be08f, "Y": 0xffb000, "V": 0xa98bff]

func inCrown(_ r: Int, _ c: Int) -> Bool {
    guard (1...10).contains(r), (0...15).contains(c) else { return false }
    let x = (Double(c) - 7.5) / 8.2, y = (Double(r) - 5) / 5.4
    return x * x + y * y <= 1
}

/// Колір кожної клітинки сітки 16×16 (nil — вимкнений світлодіод)
func cells(small: Bool) -> [[UInt32?]] {
    var g = Array(repeating: Array(repeating: UInt32?.none, count: 16), count: 16)
    for r in 0..<16 {
        for (c, ch) in mask[r].enumerated() {
            if let col = lights[ch] { g[r][c] = col; continue }
            guard inCrown(r, c) else { continue }
            let edge = [(r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)].contains { !inCrown($0.0, $0.1) }
            if edge { g[r][c] = 0x5b7aa6 } else if !small { g[r][c] = 0x22304a }
        }
    }
    return g
}

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let m = s * 100 / 1024, w = s - 2 * m              // поля як у шаблоні Big Sur
    let box = CGRect(x: m, y: m, width: w, height: w)
    let shape = CGPath(roundedRect: box, cornerWidth: w * 0.225, cornerHeight: w * 0.225, transform: nil)
    if px >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.02, color: rgb(0x000000, 0.35))
        ctx.addPath(shape); ctx.setFillColor(rgb(0x0c0f17)); ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x2b3346), rgb(0x0c0f17)] as CFArray, locations: [0, 1])!
    let c0 = CGPoint(x: box.minX + w * 0.3, y: box.maxY - w * 0.2)
    ctx.drawRadialGradient(bg, startCenter: c0, startRadius: 0, endCenter: c0, endRadius: w * 1.05, options: [.drawsAfterEndLocation])

    let small = px <= 32
    let grid = cells(small: small)
    let inset = w * 0.07, cell = (w - 2 * inset) / 16
    let dot = cell * (small ? 0.46 : 0.40)              // радіус світлодіода
    for r in 0..<16 {
        for c in 0..<16 {
            let center = CGPoint(x: box.minX + inset + (CGFloat(c) + 0.5) * cell, y: box.maxY - inset - (CGFloat(r) + 0.5) * cell)
            guard let col = grid[r][c] else {
                if !small {                                  // вимкнений світлодіод
                    ctx.setFillColor(rgb(0xffffff, 0.035))
                    ctx.fillEllipse(in: CGRect(x: center.x - dot, y: center.y - dot, width: dot * 2, height: dot * 2))
                }
                continue
            }
            let bright = col != 0x22304a && col != 0x5b7aa6
            if bright && !small {                            // сяйво
                let glow = CGGradient(colorsSpace: cs, colors: [rgb(col, 0.5), rgb(col, 0)] as CFArray, locations: [0, 1])!
                ctx.drawRadialGradient(glow, startCenter: center, startRadius: dot * 0.5, endCenter: center,
                                       endRadius: dot * (col == 0xcfd6e0 ? 1.6 : 2.4), options: [])
            }
            ctx.setFillColor(rgb(col))
            ctx.fillEllipse(in: CGRect(x: center.x - dot, y: center.y - dot, width: dot * 2, height: dot * 2))
        }
    }
    ctx.restoreGState()
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: "Resources/AppIcon.iconset")
try? FileManager.default.removeItem(at: dir)
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: dir.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: dir.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! render(1024).write(to: URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/icon.png"))
print("ok")
