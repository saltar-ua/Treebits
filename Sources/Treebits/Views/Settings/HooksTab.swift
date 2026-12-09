// Treebits — вкладка «Хуки»

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement


extension SettingsView {
    
    var hooksTab: some View {
        VStack(spacing: 0) {
            ForEach(HookStatus.agents, id: \.self) { v in hookRow(v) }
            coverageLegend.padding(.top, 8)
            Spacer(minLength: 8)
            HStack {
                Text(L("Зміни в конфігах — з копією *.treebits-backup")).font(mono(9.5)).foregroundColor(T.muted)
                Spacer()
                smallButton(L("Перевірити знову"), color: T.amber) { hooks.refresh() }
            }
        }
        .onAppear { hooks.refresh() }
    }

    func hookRow(_ v: String) -> some View {
        let st = hooks.items[v]
        let name = ["claude": "Claude", "cursor": "Cursor", "codex": "Codex", "gemini": "Gemini", "grok": "Grok"][v] ?? v
        let ok = LightState.done.color, warn = LightState.info.color
        let line: (String, Color)
        if v == "grok" {
            line = (st?.cli == true ? L("хуків немає, видно лише процес grok") : L("CLI не знайдено · хуків немає"), T.muted)
        } else if st == nil {
            line = (L("перевіряю…"), T.muted)
        } else if st!.hooked && v == "codex" {
            line = (L("! хуки є, але Codex запускає їх лише після /hooks → довірити"), warn)
        } else if st!.hooked {
            line = (v == "cursor" ? L("✓ встановлено · без червоного стану") : L("✓ встановлено · %@", "\(st!.path)"), ok)
        } else if st!.cli {
            line = (L("хуків немає · %@", "\(st!.path)"), warn)
        } else {
            line = (L("CLI не знайдено"), T.muted)
        }
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(up(name)).font(mono(12, .semibold)).foregroundColor(T.text)
                    coverageDots(v)
                }
                Text(line.0).font(mono(9.5)).foregroundColor(line.1).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 4)
            if v != "grok", let st = st {
                if st.hooked {
                    smallButton(L("Перевстановити"), color: T.amber, busy: hooks.busy == v) { hooks.run("install", v) }
                    smallButton(L("Видалити"), color: Color(hex: 0xff6a5c), busy: hooks.busy == v) { hooks.run("uninstall", v) }
                } else {
                    smallButton(L("Встановити"), color: T.amber, busy: hooks.busy == v) { hooks.run("install", v) }
                        .opacity(st.cli ? 1 : 0.35)
                        .allowsHitTesting(st.cli)
                }
            }
        }
        .frame(height: 46)
        .overlay(alignment: .bottom) { Rectangle().fill(T.line).frame(height: 1) }
    }

    /// Пояснення кольорів точок
    var coverageLegend: some View {
        let colors: [Color] = [LightState.working.color, LightState.done.color, LightState.blocked.color,
                               LightState.info.color, T.orange, LightState.cloud.color]
        let names = [L("робота"), L("готово"), L("дозвіл"), L("питання"), "API", L("хмара")]
        return HStack(spacing: 9) {
            ForEach(names.indices, id: \.self) { i in
                HStack(spacing: 3) {
                    Circle().fill(colors[i]).frame(width: 6, height: 6)
                    Text(names[i]).font(mono(9)).foregroundColor(T.muted)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// Кольорові точки станів, які агент уміє показати; сірі — недоступні. Підказка пояснює чому.
    func coverageDots(_ v: String) -> some View {
        let colors: [Color] = [LightState.working.color, LightState.done.color, LightState.blocked.color,
                               LightState.info.color, T.orange, LightState.cloud.color]
        let cov = HookStatus.coverage[v] ?? []
        let missing = HookStatus.coverageStates.indices.filter { !(cov.indices.contains($0) && cov[$0]) }
            .map { HookStatus.coverageStates[$0] }
        let tip = (HookStatus.coverageNote[v] ?? "") + (missing.isEmpty ? "" : L("\nНе видно: ") + missing.joined(separator: ", "))
        return HStack(spacing: 3) {
            ForEach(colors.indices, id: \.self) { i in
                let on = cov.indices.contains(i) && cov[i]
                Circle()
                    .fill(on ? colors[i] : T.muted.opacity(0.35))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .help(tip)
    }

    func smallButton(_ title: String, color: Color, busy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(busy ? "…" : (Theme.current.upper ? title.uppercased() : title))
                .font(mono(9.5, .bold))
                .foregroundColor(color)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .frame(height: 22)
                .overlay(RoundedRectangle(cornerRadius: Theme.current.kind == .native ? 5 : 0, style: .continuous)
                            .stroke(color.opacity(0.6), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}
