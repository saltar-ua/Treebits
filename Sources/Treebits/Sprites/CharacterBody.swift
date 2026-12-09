// Treebits — CharacterBody

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Тіло персонажа: маска (X — світиться), ряд очей (очі — два ряди «дірок»), колонки очей
struct CharacterBody {
    let rows: [String]
    let eyeRow: Int
    let eyes: [Int]
    var width: Int { rows.map { $0.count }.max() ?? 0 }
    var height: Int { rows.count }

    static func of(_ v: Vendor) -> CharacterBody {
        switch v {
        case .claude:
            // ведмедик: круглі вушка, широка голова, лапки
            return CharacterBody(rows: ["XX....XX", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX",
                                        ".XXXXXX.", ".XX..XX."], eyeRow: 3, eyes: [2, 5])
        case .codex:                                    // привид з хвилястим низом
            return CharacterBody(rows: ["..XXXX..", ".XXXXXX.", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX",
                                        "XXXXXXXX", "XX.XX.XX", "X...X..X"], eyeRow: 2, eyes: [2, 5])
        case .cursor, .grok:                            // сова
            return CharacterBody(rows: ["X......X", "XX....XX", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX", "XXXXXXXX",
                                        ".XXXXXX.", "..X..X.."], eyeRow: 3, eyes: [2, 5])
        case .gemini:                                   // медуза
            return CharacterBody(rows: ["...XXXX...", ".XXXXXXXX.", "XXXXXXXXXX", "XXXXXXXXXX", ".X.X..X.X.",
                                        ".X.X..X.X.", "X..X..X..X"], eyeRow: 2, eyes: [3, 6])
        }
    }
}
