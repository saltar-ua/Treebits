// TreebitsHook — шляхи

import Foundation
import Darwin

let home = FileManager.default.homeDirectoryForCurrentUser
let baseDir = home.appendingPathComponent(".claude/treebits")
let sessionsDir = baseDir.appendingPathComponent("sessions")
let settingsURL = home.appendingPathComponent(".claude/settings.json")
let hookMarker = "treebits-hook"

/// Агент, чиї події обробляємо (`--vendor`); за замовчуванням Claude Code.
/// Оголошено тут, а не в main.swift: так змінна доступна й у тестах.
var vendor = "claude"
