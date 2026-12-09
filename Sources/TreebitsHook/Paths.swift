// TreebitsHook — шляхи

import Foundation
import Darwin

let home = FileManager.default.homeDirectoryForCurrentUser
let baseDir = home.appendingPathComponent(".claude/treebits")
let sessionsDir = baseDir.appendingPathComponent("sessions")
let settingsURL = home.appendingPathComponent(".claude/settings.json")
let hookMarker = "treebits-hook"
