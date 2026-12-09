// Treebits — Sprite

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Кадри персонажа 14×14: 0 — вимкнено, 1 — тіло, 2 — акцент (?, z, зірочки)
enum Sprite {
    /// Берлога: ніхто не працює — ведмедик спить у печері, з неї злітають «z»
    static let denRows = [
        "..............", "..............", "..............", "..............",
        "....::::::....", "..::......::..", ".:..........:.", ":............:", ":............:",
        ":.#..#.......:", ":.#.##.......:", ":.#########..:", ":.##########.:", "::::::::::::::"]

    static func den(_ frame: Int) -> [[UInt8]] {
        var g = denRows.map { row in row.map { ch -> UInt8 in ch == "#" ? 1 : (ch == ":" ? 12 : 0) } }
        let f = abs(frame)
        for k in 0..<2 {                                  // «z» злітає вгору-вправо, нова кожні 4 кадри
            let age = (f + k * 4) % 8
            let r = 8 - age, c = 7 + age / 2
            if r >= 0 && r < 14 && c < 14 && g[r][c] == 0 { g[r][c] = 2 }
        }
        return g
    }

    static func grid(_ mood: Mood, _ frame: Int, vendor: Vendor = .claude) -> [[UInt8]] {
        if mood == .den { return den(frame) }
        let b = CharacterBody.of(vendor)
        var g = Array(repeating: Array(repeating: UInt8(0), count: 14), count: 14)
        func on(_ r: Int, _ c: Int, _ v: UInt8 = 1) {
            if r >= 0 && r < 14 && c >= 0 && c < 14 { g[r][c] = v }
        }
        let f = abs(frame)
        let f2 = f % 2, f4 = f % 4
        let w = b.width, er = b.eyeRow
        var r0 = min(5, 13 - b.height), c0 = (14 - w) / 2
        switch mood {
        case .happy: r0 -= f2
        case .confused: c0 += f2
        case .sleeping, .cloud: r0 += 1
        case .dizzy: c0 += [0, 1, 0, -1][f4]
        case .waving: c0 = min(c0, 11 - w)              // щоб було місце для руки справа
        default: break
        }
        for (r, row) in b.rows.enumerated() {
            for (c, ch) in row.enumerated() where ch == "X" { on(r0 + r, c0 + c) }
        }
        func hole(_ r: Int, _ c: Int) { on(r0 + r, c0 + c, 0) }
        func eyes(_ cols: [Int]) { for c in cols { hole(er, c); hole(er + 1, c) } }
        let e = b.eyes

        let style = Theme.current.kind
        if style == .matrix {                            // «Матриця»: чорні окуляри замість очей
            for (c, ch) in b.rows[er].enumerated() where ch == "X" { on(r0 + er, c0 + c, 9) }
            let lenses = [(e[0] - 1, e[0]), (e[1], e[1] + 1)]
            for (a, bb) in lenses { for rr in [er + 1, er + 2] { hole9(rr, a); hole9(rr, bb) } }
            if mood == .happy {
                on(r0 + er + 1, c0 + lenses[0].0, 10); on(r0 + er + 1, c0 + lenses[1].0, 10)
                for c in e[0]...e[1] { hole9(er + 3, c) }
            } else {
                let l = lenses[f2]; on(r0 + er + 1, c0 + l.0, 10)
            }
        }
        func hole9(_ r: Int, _ c: Int) {
            let rr = r0 + r, cc = c0 + c
            if rr >= 0 && rr < 14 && cc >= 0 && cc < 14 && g[rr][cc] != 0 { g[rr][cc] = 9 }
        }
        let skipEyes = style == .matrix

        switch mood {
        case .den: break
        case .working:                                   // оглядається і «друкує»
            if !skipEyes { eyes(f4 < 2 ? e.map { $0 - 1 } : e.map { $0 + 1 }) }
            on(r0 + 3 + f2, c0 - 1)
            on(r0 + 4 - f2, c0 + w)
        case .happy:                                     // очі-усмішки, підстрибує, іскри
            if !skipEyes { for x in e { hole(er, x); hole(er + 1, x - 1); hole(er + 1, x + 1) } }
            if f2 == 1 { on(1, 1, 2); on(0, 12, 2) } else { on(0, 2, 2); on(2, 12, 2) }
        case .confused:                                  // різні очі, хитається, «?» над головою
            if !skipEyes { hole(er, e[0]); hole(er + 1, e[0]); hole(er + 1, e[1]) }
            if f % 3 != 2 {
                for (r, c) in [(0, 10), (0, 11), (0, 12), (1, 12), (2, 11), (4, 11)] { on(r, c, 2) }
            }
        case .waving:                                    // махає правою рукою
            if !skipEyes { eyes(e) }
            on(r0 + 4, c0 - 1)
            on(r0 + 2, c0 + w); on(r0 + 1, c0 + w + 1)
            on(r0, c0 + w + 1 + f2); on(r0 - 1, c0 + w + 1 + f2)
        case .sleeping:                                  // заплющені очі й «z»
            if !skipEyes { for x in e { hole(er + 1, x - 1); hole(er + 1, x) } }
            let k = f % 3
            if k > 0 {
                let r = 3 - k, c = 10 + k - 1
                for (a, bb) in [(0, 0), (0, 1), (0, 2), (1, 1), (2, 0), (2, 1), (2, 2)] { on(r + a, c + bb, 2) }
            }
            if k == 2 { on(0, 13, 2) }
        case .cloud:                                     // дивиться вгору на хмарку, по ній біжать крапки
            if !skipEyes { eyes(e.map { $0 }); for x in e { hole(er - 1, x); on(r0 + er + 1, c0 + x) } }
            for (r, c) in [(0, 10), (0, 11), (1, 9), (1, 10), (1, 11), (1, 12), (2, 8), (2, 9), (2, 10), (2, 11), (2, 12), (2, 13)] { on(r, c, 2) }
            on(2, 8 + f % 6, 11)                         // крапка біжить по хмарці
        case .dizzy:                                     // очі-хрестики, зірочки кружляють
            if !skipEyes { for x in e { hole(er - 1, x - 1); hole(er - 1, x + 1); hole(er, x); hole(er + 1, x - 1); hole(er + 1, x + 1) } }
            let ring = [(2, 1), (0, 4), (0, 9), (2, 12), (4, 13), (4, 0)]
            for i in [0, 2, 4] { let p = ring[(i + f) % ring.count]; on(p.0, p.1, 2) }
        }

        if style == .asgard && mood != .den {            // «Асгард»: шолом із золотим обручем і рогами
            if b.rows.count > 1 { for c in 1...min(6, w - 1) where g.indices.contains(r0 + 1) { on(r0 + 1, c0 + c, 13) } }
            for (r, c) in [(r0, c0 - 1), (r0 - 1, c0 - 1), (r0 - 2, c0)] { on(r, c, 14) }
            for (r, c) in [(r0, c0 + w), (r0 - 1, c0 + w), (r0 - 2, c0 + w - 1)] { on(r, c, 14) }
        }
        if style == .cyber {                             // праве око — пурпуровий імплант із лінією до краю голови
            for rr in [er, er + 1] {
                let row = r0 + rr
                guard row >= 0 && row < 14 else { continue }
                var eye: Int?
                for c in stride(from: min(13, c0 + w - 1), through: max(0, c0), by: -1) {
                    let mc = c - c0
                    if g[row][c] == 0, mc >= 0, mc < b.rows[rr].count,
                       Array(b.rows[rr])[mc] == "X" { eye = c; break }
                }
                if let ec = eye {
                    g[row][ec] = 3
                    if rr == er { for c in (ec + 1)..<min(14, c0 + w) where g[row][c] == 1 { g[row][c] = 4 } }
                }
            }
        }
        if style == .matrix { rain(&g, mood, f) }
        return g
    }

    /// Цифровий дощ у вимкнених пікселях: 5 — голова, 6…7 — хвіст. Тьмяний і рідкий (3–4 краплі),
    /// а навколо персонажа лишається чорне поле в одну клітинку, щоб його було добре видно.
    static func rain(_ g: inout [[UInt8]], _ mood: Mood, _ f: Int) {
        var near = Array(repeating: Array(repeating: false, count: 14), count: 14)
        for r in 0..<14 { for c in 0..<14 where g[r][c] != 0 {
            for dr in -1...1 { for dc in -1...1 {
                let rr = r + dr, cc = c + dc
                if rr >= 0 && rr < 14 && cc >= 0 && cc < 14 { near[rr][cc] = true }
            } }
        } }
        let cycle = 18
        var t: Int
        switch mood {
        case .working, .waving: t = f / 2                                   // повільно
        case .happy: t = 7                                                  // дощ завмирає
        case .confused: t = f + (f % 3 == 0 ? (f * 13) % 5 : 0)            // смикається
        case .sleeping: t = f / 3
        default: t = f
        }
        let drops = mood == .sleeping ? 2 : 4
        for k in 0..<drops {
            let phase = k * cycle / drops
            let epoch = (t + phase) / cycle                                 // кожна крапля падає в новій колонці
            let col0 = (k * 5 + epoch * 7 + 3) % 14
            let head = (t + phase) % cycle - 2
            for d in 0...2 {
                let r = head - d
                var c = col0
                if mood == .dizzy { c = (col0 + r + 14) % 14 }              // закручується по діагоналі
                guard r >= 0 && r < 14, g[r][c] == 0, !near[r][c] else { continue }
                g[r][c] = UInt8(5 + d)
            }
        }
    }
}
