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
    static let setBtnH: CGFloat = 34
    static let labelH: CGFloat = 13
    /// Ширина корпусу
    static var housingW: CGFloat { (matrixSide + 2 * housingPad).rounded(.up) }
    /// Корпус одного агента: назва, матриця, лічильники. Завжди однакового розміру.
    static var unitH: CGFloat { (housingPad + labelH + 6 + matrixSide + 8 + counterH + housingPad).rounded(.up) }
    /// Блок з ключем налаштувань під стовпчиком
    static var wrenchH: CGFloat { housingPad + setBtnH + housingPad }
    /// Стовпчик корпусів (по одному на агента) + ключ
    static func stack(_ n: Int) -> CGSize { CGSize(width: housingW, height: CGFloat(max(n, 1)) * unitH + wrenchH) }
    static let margin: CGFloat = 4
    static let expandedWidth: CGFloat = 460    // ширина панелі, що прилягає до корпусу
    static let headerH: CGFloat = 40
    static let colHeaderH: CGFloat = 24
    static let rowH: CGFloat = 62
    static let rowGap: CGFloat = 3
    static let moreH: CGFloat = 22
    static let emptyH: CGFloat = 56
    static let maxRows = 8
    static let subToggleH: CGFloat = 22
    static let subRowH: CGFloat = 36
    static let maxSubRows = 6
    static var settingsH: CGFloat { 392 }
    static let bgToggleH: CGFloat = 20
    static let bgRowH: CGFloat = 20
    static let maxBgRows = 4

    static func bgKey(_ owner: String) -> String { "bg:" + owner }

    static let bgLineH: CGFloat = 13           // другий рядок: останній рядок виводу

    static func bgRowHeight(_ t: BgTask) -> CGFloat { bgRowH + (t.lastLine == nil ? 0 : bgLineH) }

    static func bgHeight(_ tasks: [BgTask], collapsed: Bool) -> CGFloat {
        if tasks.isEmpty { return 0 }
        var h = bgToggleH
        if !collapsed {
            h += tasks.prefix(maxBgRows).reduce(0) { $0 + bgRowHeight($1) }
            if tasks.count > maxBgRows { h += moreH }
        }
        return h
    }

    /// Розділ «В роботі» розгорнутий, доки його не згорнули (ключ run:); «Готово» згорнутий, доки не розгорнули (ключ doneOpen:)
    static func runKey(_ sid: String) -> String { "run:" + sid }
    static func doneKey(_ sid: String) -> String { "doneOpen:" + sid }
    static func runOpen(_ sid: String, _ set: Set<String>) -> Bool { !set.contains(runKey(sid)) }
    static func doneOpen(_ sid: String, _ set: Set<String>) -> Bool { set.contains(doneKey(sid)) }

    static func blockHeight(_ s: Session, collapsed set: Set<String>) -> CGFloat {
        var h = rowH + bgHeight(s.bg, collapsed: set.contains(bgKey(s.id)))
        let run = s.subagents.filter { $0.running }
        let done = s.subagents.filter { !$0.running }
        if !run.isEmpty {
            h += subToggleH
            if runOpen(s.id, set) {
                for a in run.prefix(maxSubRows) {
                    h += subRowH + bgHeight(a.bg, collapsed: set.contains(bgKey(a.id)))
                }
                if run.count > maxSubRows { h += moreH }
            }
        }
        if !done.isEmpty {
            h += subToggleH
            if doneOpen(s.id, set) {
                for a in done.prefix(maxSubRows) {
                    h += subRowH + bgHeight(a.bg, collapsed: set.contains(bgKey(a.id)))
                }
                if done.count > maxSubRows { h += moreH }
            }
        }
        return h
    }

    static let sectionH: CGFloat = 24

    /// Рядок списку сесій: заголовок розділу або сесія
    enum ListItem: Identifiable {
        case section(SessionGroup, [Session])
        case session(Session)
        var id: String {
            switch self {
            case .section(let g, _): return "section:" + g.rawValue
            case .session(let s): return s.id
            }
        }
    }

    /// Сесії за розділами, як лічильники під матрицею: «Потребує уваги», «Готово», «В роботі», «Неактивні».
    /// Заголовки — лише коли розділів більше одного (з фільтром він завжди один).
    static func listItems(_ sessions: [Session]) -> [ListItem] {
        let groups = SessionGroup.allCases.map { g in (g, sessions.filter { sessionGroup($0) == g }) }.filter { !$0.1.isEmpty }
        if groups.count < 2 { return sessions.map { .session($0) } }
        return groups.flatMap { g, list in [ListItem.section(g, list)] + list.map { .session($0) } }
    }

    /// Розмір панелі сесій (без корпусу)
    static func panel(_ sessions: [Session], collapsed: Set<String>) -> CGSize {
        if sessions.isEmpty { return CGSize(width: expandedWidth, height: headerH + 1 + emptyH) }
        // висота — як у перших maxRows сесій (з заголовками розділів перед ними); решта гортається
        var h = headerH + 1 + colHeaderH + 12, n = 0, rows = 0
        for item in listItems(sessions) {
            if case .session = item, rows == maxRows { break }
            switch item {
            case .section: h += sectionH
            case .session(let s): h += blockHeight(s, collapsed: collapsed); rows += 1
            }
            n += 1
        }
        return CGSize(width: expandedWidth, height: h + CGFloat(n - 1) * rowGap)
    }

    static func panelSize(_ sessions: [Session], collapsed: Set<String>, settings: Bool) -> CGSize {
        settings ? CGSize(width: expandedWidth, height: settingsH) : panel(sessions, collapsed: collapsed)
    }
}
