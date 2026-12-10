// Treebits — вкладка «Системні»

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement


extension SettingsView {
    static func langName(_ c: String) -> String {
        c == "uk" ? "Українська" : c == "en" ? "English" : L("Системна")
    }

    /// Одна клавіша комбінації: символ і коротка назва в рамці «клавіші»
    func keycap(_ symbol: String, _ name: String?) -> some View {
        let native = Theme.current.kind == .native
        return HStack(spacing: 3) {
            Text(symbol).font(.system(size: 11, weight: .semibold))
            if let n = name { Text(Theme.current.upper ? n.uppercased() : n).font(mono(9.5, .semibold)) }
        }
        .foregroundColor(T.text)
        .padding(.horizontal, 6)
        .frame(minWidth: 22, minHeight: 22, maxHeight: 22)
        .background(RoundedRectangle(cornerRadius: native ? 5 : 0, style: .continuous).fill(T.line.opacity(native ? 0.6 : 0.35)))
        .overlay(RoundedRectangle(cornerRadius: native ? 5 : 0, style: .continuous).stroke(T.line2, lineWidth: 1))
    }

    var systemTab: some View {
        VStack(spacing: 0) {
            toggleRow(L("АВТОЗАПУСК"), hint: L("при вході в macOS"), on: ui.autostart) { ui.setAutostart($0) }
            infoRow(L("ГАРЯЧА КЛАВІША"), hint: L("показати або сховати панель")) {
                HStack(spacing: 4) {
                    keycap("⌘", "Cmd")
                    Text("+").font(mono(10, .bold)).foregroundColor(T.muted)
                    keycap("⇧", "Shift")
                    Text("+").font(mono(10, .bold)).foregroundColor(T.muted)
                    keycap("K", nil)
                }
            }
            dropdownRow(L("МОВА"), id: "lang", value: SettingsView.langName(ui.lang),
                        items: ["system", "uk", "en"].map { c in (SettingsView.langName(c), ui.lang == c, { ui.lang = c }) })
                .zIndex(1)
            accessRow
            infoRow(L("ДАНІ"), hint: "~/.claude/treebits") {
                smallButton(L("Відкрити у Finder"), color: T.amber) {
                    NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/treebits"))
                }
            }
            infoRow(L("ВЕРСІЯ"), hint: "Treebits \(appVersion)") {
                smallButton("GitHub", color: T.amber) { if let u = URL(string: projectURL) { NSWorkspace.shared.open(u) } }
            }
            Spacer(minLength: 8)
            HStack {
                Button { NSApp.terminate(nil) } label: {
                    Text(Theme.current.upper ? L("ВИЙТИ З TREEBITS") : L("Вийти з Treebits"))
                        .font(mono(10.5, .bold))
                        .foregroundColor(Color(hex: 0xff6a5c))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .overlay(Rectangle().stroke(Color(hex: 0xff6a5c, opacity: 0.6), lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
    }

    /// Accessibility: без нього «OPEN» не піднімає потрібне вікно редактора чи термінала.
    /// Після кожного ./install.sh підпис застосунку новий, і старий дозвіл перестає діяти,
    /// хоча перемикач у System Settings лишається увімкненим, тож стан перевіряємо самі.
    var accessRow: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            let on = AXIsProcessTrusted()
            infoRow(L("ДОСТУП"), hint: on ? L("Accessibility увімкнено") : L("вимкни й увімкни Treebits у списку")) {
                HStack(spacing: 8) {
                    Circle().fill(on ? LightState.done.color : LightState.blocked.color).frame(width: 7, height: 7)
                    if !on {
                        smallButton(L("Налаштування"), color: T.amber) {
                            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)   // додає Treebits у список
                            if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                NSWorkspace.shared.open(u)
                            }
                        }
                    }
                }
            }
            .help(L("Потрібен, щоб «OPEN» піднімав саме вікно сесії в Cursor, VS Code та інших застосунках"))
        }
    }

    func infoRow<V: View>(_ label: String, hint: String, @ViewBuilder trailing: () -> V) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(up(label)).font(mono(12, .semibold)).foregroundColor(T.text)
                Text(hint).font(mono(10)).foregroundColor(T.muted)
            }
            Spacer()
            trailing()
        }
        .frame(height: 42)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    /// Рядок з випадним списком: поточне значення й шеврон; список розкривається тут же, у панелі
}
