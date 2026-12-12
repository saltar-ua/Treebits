// Treebits — Geo

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

enum DockEdge: String, CaseIterable {
    case right, left, top, bottom
    var vertical: Bool { self == .left || self == .right }
    var title: String {
        switch self {
        case .right: return L("Правий край")
        case .left: return L("Лівий край")
        case .top: return L("Верхній край")
        case .bottom: return L("Нижній край")
        }
    }
}

enum Geo {
    static var lamp: CGFloat = 34          // змінюється в налаштуваннях «Розмір»: 24 / 34 / 46
    /// Діаметр одного «світлодіода» матриці
    static var dot: CGFloat { lamp < 30 ? 4 : (lamp < 40 ? 5 : 6) }
    static let dotGap: CGFloat = 1
    static var matrixInner: CGFloat { 14 * dot + 13 * dotGap }
    static var matrixSide: CGFloat { matrixInner + 2 * 5 }
    static let housingPad: CGFloat = 10
    static let counterH: CGFloat = 14
    static let chipH: CGFloat = 16             // чипи ⑂ саб-агенти · >_ фонові процеси під лічильниками
    static let titleBarH: CGFloat = 28      // шапка стовпчика: назва Treebits і шестерня налаштувань
    static let labelH: CGFloat = 13
    /// Ширина корпусу
    static var housingW: CGFloat { (matrixSide + 2 * housingPad).rounded(.up) }
    /// Корпус одного агента: назва, матриця, лічильники, чипи. Завжди однакового розміру.
    static var unitH: CGFloat { (housingPad + labelH + 6 + matrixSide + 8 + counterH + 5 + chipH + housingPad).rounded(.up) }
    /// Шапка над стовпчиком: спільна для всіх агентів
    static var stackHeadH: CGFloat { titleBarH + (Theme.current.asgard ? 8 : 0) }   // в «Асгарді» над шапкою рядок рун
    /// Шапка + стовпчик корпусів (по одному на агента)
    static func stack(_ n: Int) -> CGSize { CGSize(width: housingW, height: stackHeadH + CGFloat(max(n, 1)) * unitH) }
    static let margin: CGFloat = 4
    static let expandedWidth: CGFloat = 460    // ширина панелі, що прилягає до корпусу
    static let headerH: CGFloat = 40
    static let tabBarH: CGFloat = 28            // на місці колишнього рядка «Час · Проєкт · стан» (24) — панель не вища
    static let rowH: CGFloat = 62
    static let rowGap: CGFloat = 3
    static let moreH: CGFloat = 22
    static let emptyH: CGFloat = 56
    static let maxRows = 8
    static let subToggleH: CGFloat = 22
    static let subRowH: CGFloat = 36
    static let maxSubRows = 6
    static var settingsH: CGFloat { 392 }
    static let bgRowH: CGFloat = 22            // перший рядок фонового процесу з відступами
    static let maxBgRows = 4

    /// Ключ згортання процесів саб-агента
    static func bgKey(_ owner: String) -> String { "bg:" + owner }

    static let bgLineH: CGFloat = 13           // другий рядок: останній рядок виводу

    static func bgRowHeight(_ t: BgTask) -> CGFloat { bgRowH + (t.lastLine == nil ? 0 : bgLineH) }

    /// Розділ «В роботі» розгорнутий, доки його не згорнули (ключ run:); «Готово» згорнутий, доки не розгорнули (ключ doneOpen:)
    static func runKey(_ sid: String) -> String { "run:" + sid }
    static func doneKey(_ sid: String) -> String { "doneOpen:" + sid }
    static func runOpen(_ sid: String, _ set: Set<String>) -> Bool { !set.contains(runKey(sid)) }
    static func doneOpen(_ sid: String, _ set: Set<String>) -> Bool { set.contains(doneKey(sid)) }

    /// Сесія разом з деревом саб-агентів і фонових процесів під нею
    static func blockHeight(_ s: Session, collapsed set: Set<String>) -> CGFloat {
        rowH + Tree.rows(s, collapsed: set).reduce(0) { $0 + $1.height }
    }

    /// Розмір панелі сесій (без корпусу): sessions — сесії поточної вкладки
    static func panel(_ sessions: [Session], collapsed: Set<String>) -> CGSize {
        if sessions.isEmpty { return CGSize(width: expandedWidth, height: headerH + 1 + emptyH) }
        // висота — як у перших maxRows сесій вкладки; решта гортається
        let first = sessions.prefix(maxRows)
        let h = headerH + 1 + tabBarH + 8 + first.reduce(0) { $0 + blockHeight($1, collapsed: collapsed) }
        return CGSize(width: expandedWidth, height: h + CGFloat(first.count - 1) * rowGap)
    }

    static func panelSize(_ sessions: [Session], collapsed: Set<String>, settings: Bool) -> CGSize {
        settings ? CGSize(width: expandedWidth, height: settingsH) : panel(sessions, collapsed: collapsed)
    }
}
