// Treebits — пауза, стоп і продовження сесій та саб-агентів
//
// Пауза: файл ~/.claude/treebits/control/<session_id>.json читає хук treebits-hook на кожному кроці
// й каже Claude Code зупинитися (див. TreebitsHook/Control.swift). Стоп: процес сесії й усі його
// нащадки заморожуються сигналом SIGSTOP; «Продовжити» шле SIGCONT тим самим процесам.

import AppKit
import Darwin

let controlDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/treebits/control")

func controlURL(_ id: String) -> URL {
    controlDir.appendingPathComponent(id.replacingOccurrences(of: "/", with: "_") + ".json")
}

func readControl(_ id: String) -> [String: Any] {
    guard let data = try? Data(contentsOf: controlURL(id)),
          let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
    return d
}

/// Записує файл керування; порожній — видаляє
func writeControl(_ id: String, _ c: [String: Any]) {
    let url = controlURL(id)
    let agents = c["agents"] as? [String: String] ?? [:]
    if c["session"] == nil && agents.isEmpty {
        try? FileManager.default.removeItem(at: url)
        return
    }
    try? FileManager.default.createDirectory(at: controlDir, withIntermediateDirectories: true)
    if let data = try? JSONSerialization.data(withJSONObject: c) { try? data.write(to: url, options: .atomic) }
}

/// Стан керування сесією з файлу керування й файлу сесії (state «paused» ставить хук, коли агент зупинився)
func sessionControl(_ c: [String: Any], hookState: LightState) -> SessionControl {
    if (c["session"] as? String) == "stop" {
        return .stopped(Date(timeIntervalSince1970: c["stopped_at"] as? Double ?? Date().timeIntervalSince1970))
    }
    if hookState == .paused { return .paused }
    if (c["session"] as? String) == "pause" { return .pausing }
    return .none
}

/// Заморожувати можна лише процес агента: pid міг уже дістатися іншій програмі
/// Чи це справді процес агента (захист від чужого pid). Встановлений Claude Code — це
/// ~/.local/share/claude/versions/2.1.346, тож назва процесу — номер версії; дивимось і на шлях.
func isAgentProcess(_ pid: Int32) -> Bool {
    guard pid > 1, let name = procInfo(pid)?.name.lowercased() else { return false }
    if name.contains("claude") || name == "node" || name == "bun" { return true }
    var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
    guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return false }
    return String(cString: buf).lowercased().contains("claude")
}

extension Store {
    /// Пауза: агент доробляє поточний крок і зупиняється
    func pause(_ s: Session) {
        guard s.controllable, s.control == .none else { return }
        var c = readControl(s.id)
        c["session"] = "pause"
        c["requested_at"] = Date().timeIntervalSince1970
        writeControl(s.id, c)
        reload()
    }

    /// Стоп: заморожує процес сесії разом із саб-агентами, командами й фоновими процесами
    func freeze(_ s: Session) {
        guard s.controllable, isAgentProcess(s.pid) else { return }
        if case .stopped = s.control { return }
        let pids = [s.pid] + procs.descendantPids(of: s.pid)
        for p in pids { kill(p, SIGSTOP) }
        var c = readControl(s.id)
        c["session"] = "stop"
        c["pids"] = pids.map { Int($0) }
        c["stopped_at"] = Date().timeIntervalSince1970
        writeControl(s.id, c)
        reload()
    }

    /// Продовжити: розморожує процеси; якщо агент зупинився на паузу — пише в сесію «продовжуй»;
    /// пауза, що ще не спрацювала, просто скасовується
    func resume(_ s: Session) {
        var c = readControl(s.id)
        if (c["session"] as? String) == "stop" {
            let stored = (c["pids"] as? [Int] ?? []).map { Int32($0) }
            let now = s.pid > 0 && isAlive(s.pid) ? [s.pid] + procs.descendantPids(of: s.pid) : []
            for p in Set(stored + now) where p > 1 { kill(p, SIGCONT) }   // SIGCONT незамороженому процесу нічого не робить
        }
        for k in ["session", "pids", "stopped_at", "requested_at"] { c[k] = nil }
        writeControl(s.id, c)
        if s.state == .paused { restore(s) }
        reload()
    }

    /// Пауза одного саб-агента: він доробляє поточний крок, зупиняється й звітує головному агенту
    func pauseAgent(_ s: Session, _ a: SubAgent) {
        guard s.controllable, let id = a.agentId else { return }
        var c = readControl(s.id)
        var agents = c["agents"] as? [String: String] ?? [:]
        agents[id] = "pause"
        c["agents"] = agents
        writeControl(s.id, c)
        reload()
    }

    /// Продовжити саб-агента: якщо він уже зупинився — просимо головного агента продовжити саме його
    func resumeAgent(_ s: Session, _ a: SubAgent) {
        guard let id = a.agentId else { return }
        var c = readControl(s.id)
        var agents = c["agents"] as? [String: String] ?? [:]
        agents[id] = nil
        c["agents"] = agents
        writeControl(s.id, c)
        if s.agentsStopped.contains(id) {
            Restorer.restore(s, text: L("Продовж роботу саб-агента «%@» (agent id %@): я ставив його на паузу в Treebits.", a.title, id)) { _ in }
        }
        reload()
    }
}
