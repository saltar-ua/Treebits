// Treebits — монітори: на якому стоїть корпус

import AppKit

/// Монітор у списку вибору
struct ScreenChoice: Equatable {
    let id: String
    let name: String
    let primary: Bool               // з рядком меню
}

enum Screens {
    /// UUID дисплея: не змінюється після перезапуску й перепідключення, на відміну від номера
    static func id(_ s: NSScreen) -> String? {
        guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(n.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func screen(id: String?) -> NSScreen? {
        guard let id else { return nil }
        return NSScreen.screens.first { Self.id($0) == id }
    }

    /// Монітор під курсором
    static var underMouse: NSScreen? {
        let p = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) }
    }

    static var choices: [ScreenChoice] {
        NSScreen.screens.enumerated().compactMap { i, s in
            Self.id(s).map { ScreenChoice(id: $0, name: s.localizedName, primary: i == 0) }
        }
    }
}
