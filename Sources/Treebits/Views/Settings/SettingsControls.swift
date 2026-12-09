// Treebits — спільні рядки налаштувань (список, перемикачі, сегменти)

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement


extension SettingsView {
    func dropdownRow(_ label: String, id: String, value: String, items: [(String, Bool, () -> Void)]) -> some View {
        let isOpen = openMenu == id
        let native = Theme.current.kind == .native
        return HStack(spacing: 10) {
            Text(up(label)).font(mono(12, .semibold)).foregroundColor(T.text)
            Spacer()
            Button { openMenu = isOpen ? nil : id } label: {
                HStack(spacing: 8) {
                    Text(up(value)).font(mono(10.5, .bold)).foregroundColor(T.text)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .bold))
                        .foregroundColor(T.amber)
                }
                .padding(.horizontal, 8)
                .frame(minWidth: 130, minHeight: 22, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous).fill(native ? T.cell : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous).stroke(isOpen ? T.amber : T.line2, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                if isOpen {
                    VStack(spacing: 0) {
                        ForEach(0..<items.count, id: \.self) { i in
                            Button {
                                items[i].2()
                                openMenu = nil
                            } label: {
                                HStack {
                                    Text(up(items[i].0)).font(mono(10.5, .bold))
                                    Spacer()
                                    if items[i].1 { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
                                }
                                .foregroundColor(items[i].1 ? T.onAccent : T.text)
                                .padding(.horizontal, 8)
                                .frame(width: 130, height: 24)
                                .background(items[i].1 ? T.amber : Color.clear)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous).fill(T.panel))
                    .overlay(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous).stroke(T.amber, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: native ? 6 : 0, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                    .offset(y: 26)
                }
            }
        }
        .frame(height: 38)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    var quietRangeRow: some View {
        HStack(spacing: 10) {
            Text(String(format: "%02d:00–%02d:00", ui.quietStart, ui.quietEnd))
                .font(mono(12, .semibold)).foregroundColor(T.text)
            Spacer()
            HStack(spacing: 0) {
                ForEach([22, 23, 0], id: \.self) { h in
                    segment(String(format: "%02d", h), active: ui.quietStart == h, activeBg: T.amber) { ui.quietStart = h }
                }
            }
            .overlay(Rectangle().stroke(T.line2, lineWidth: 1))
            Text("–").font(mono(11)).foregroundColor(T.muted)
            HStack(spacing: 0) {
                ForEach([7, 8, 9], id: \.self) { h in
                    segment(String(format: "%02d", h), active: ui.quietEnd == h, activeBg: T.amber) { ui.quietEnd = h }
                }
            }
            .overlay(Rectangle().stroke(T.line2, lineWidth: 1))
        }
        .frame(height: 38)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    func toggleRow(_ label: String, hint: String, on: Bool, set: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(up(label)).font(mono(12, .semibold)).foregroundColor(T.text)
                Text(hint).font(mono(10)).foregroundColor(T.muted)
            }
            Spacer()
            HStack(spacing: 0) {
                segment(L("ВКЛ"), active: on, activeBg: T.amber) { set(true) }
                segment(L("ВИКЛ"), active: !on, activeBg: T.text) { set(false) }
            }
            .overlay(Rectangle().stroke(T.line2, lineWidth: 1))
        }
        .frame(height: 42)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    /// Режим показу: підписи сегментів однакові в усіх мовах
    var modeRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(up(L("РЕЖИМ"))).font(mono(12, .semibold)).foregroundColor(T.text)
                Text(ui.displayMode == .top ? L("завжди видно") : L("ховається, з'являється, коли агент кличе"))
                    .font(mono(9.5)).foregroundColor(T.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                segment("ALWAYS ON TOP", active: ui.displayMode == .top, activeBg: T.amber) { ui.displayMode = .top }
                segment("IMPORTANT", active: ui.displayMode == .important, activeBg: T.amber) { ui.displayMode = .important }
            }
            .overlay(Rectangle().stroke(T.line2, lineWidth: 1))
            .fixedSize()
        }
        .frame(height: 42)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    func choiceRow(_ label: String, _ items: [(String, Bool, () -> Void)]) -> some View {
        HStack(spacing: 10) {
            Text(up(label)).font(mono(12, .semibold)).foregroundColor(T.text)
            Spacer()
            HStack(spacing: 0) {
                ForEach(0..<items.count, id: \.self) { i in
                    segment(items[i].0, active: items[i].1, activeBg: T.amber, action: items[i].2)
                }
            }
            .overlay(Rectangle().stroke(T.line2, lineWidth: 1))
        }
        .frame(height: 38)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    func segment(_ title: String, active: Bool, activeBg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(up(title))
                .font(mono(10.5, .bold))
                .foregroundColor(active ? T.onAccent : T.muted)
                .padding(.horizontal, 8)
                .frame(minWidth: 26, minHeight: 22)
                .background(active ? activeBg : Color.clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
