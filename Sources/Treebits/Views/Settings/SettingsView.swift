// Treebits — SettingsView: заголовок, вкладки й перемикання між ними

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var ui: UIState
    @State var openMenu: String? = nil

    @ObservedObject var hooks = HookStatus.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Theme.current.asgard ? L("Налаштування") : up(L("Налаштування"))).font(titleFont(12)).foregroundColor(Theme.current.kind == .native ? T.text : T.amber)
                Spacer()
                Button { ui.expanded = false } label: {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(T.dim)
                .help(L("Згорнути"))
            }
            .frame(height: 32)
            if Theme.current.asgard { BifrostLine() } else { Rectangle().fill(Theme.current.kind == .native ? T.line : T.amber).frame(height: 1) }

            tabBar
            Group {
                switch ui.settingsTab {
                case "notify": notifyTab
                case "hooks": hooksTab
                case "system": systemTab
                default: lookTab
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(width: Geo.expandedWidth, height: Geo.settingsH, alignment: .topLeading)
        .background(PanelBackground())
        .modifier(PhosphorGlow())
    }

    // MARK: вкладки

    static var tabs: [(id: String, title: String)] { [("look", L("Вигляд")), ("notify", L("Сповіщення")), ("hooks", L("Хуки")), ("system", L("Системні"))] }

    var tabBar: some View {
        let native = Theme.current.kind == .native
        return HStack(spacing: 4) {
            ForEach(SettingsView.tabs, id: \.id) { t in
                let on = ui.settingsTab == t.id
                Button { openMenu = nil; ui.settingsTab = t.id; if t.id == "hooks" { hooks.refresh() } } label: {
                    Text(up(t.title))
                        .font(mono(10.5, .bold))
                        .foregroundColor(on ? T.onAccent : T.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous).fill(on ? T.amber : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous).stroke(on ? T.amber : T.line2, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
    }
}
