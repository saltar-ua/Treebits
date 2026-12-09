// Treebits — Mood

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

/// Настрій піксельного персонажа на матриці
enum Mood {
    case working, happy, confused, waving, sleeping, dizzy, cloud, den

    var color: Color {
        switch self {
        case .working: return Color(hex: 0x5aa9ff)
        case .happy: return Color(hex: 0x5be08f)
        case .confused: return Color(hex: 0xff4d3d)
        case .waving: return Color(hex: 0xffb000)
        case .sleeping: return Color(hex: 0x8a857c)
        case .dizzy: return Color(hex: 0xff8a3d)
        case .cloud: return Color(hex: 0xa98bff)
        case .den:
            switch Theme.current.kind {
            case .asgard: return Color(hex: 0xf2c76e)
            case .cyber: return Color(hex: 0xff2bd6)
            case .matrix: return Color(hex: 0x00ff41)
            case .native: return Color(hex: 0xe5e5ea)
            }
        }
    }
    /// Тьмяні стіни берлоги
    static var denDim: Color {
        switch Theme.current.kind {
        case .asgard: return Color(hex: 0x4a3a1e)
        case .cyber: return Color(hex: 0x3d1a52)
        case .matrix: return Color(hex: 0x0a3a18)
        case .native: return Color(hex: 0x3a3a3c)
        }
    }
    var accent: Color {
        if Theme.current.asgard && self != .den { return Color(hex: 0xfff3c4) }   // іскри й «z» у «Асгарді»
        switch self {
        case .den:
            switch Theme.current.kind {
            case .asgard: return Color(hex: 0xfff3c4)
            case .cyber: return Color(hex: 0x00f0ff)
            case .matrix: return Color(hex: 0xd6ffe0)
            case .native: return .white
            }
        case .happy: return Color(hex: 0xfff6c2)
        case .sleeping: return Color(hex: 0xcfc9bd)
        case .dizzy: return Color(hex: 0xffe14d)
        default: return Color(hex: 0xf1ede4)
        }
    }
}
