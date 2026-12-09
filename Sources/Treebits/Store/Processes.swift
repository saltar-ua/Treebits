// Treebits — Processes

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

func procInfo(_ pid: pid_t) -> (ppid: pid_t, name: String)? {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let name = withUnsafeBytes(of: &info.kp_proc.p_comm) { raw -> String in
        String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
    return (info.kp_eproc.e_ppid, name)
}

func fileMTime(_ path: String?) -> Date? {
    guard let p = path else { return nil }
    return (try? FileManager.default.attributesOfItem(atPath: p))?[.modificationDate] as? Date
}

func isAlive(_ pid: Int32) -> Bool {
    kill(pid, 0) == 0 || errno == EPERM
}

/// Інкрементально читає транскрипт і збирає фонові задачі Bash (run_in_background).
/// Формати Claude Code: tool_use Bash з input.run_in_background=true → tool_result з
/// toolUseResult.backgroundTaskId; завершення — <task-notification> з <task-id> і <status>
/// (completed/failed/killed/stopped) або виклик TaskStop/KillShell з task_id/shell_id.
final class BgScanner {
    private struct FileState {
        var offset: UInt64 = 0
        var launches: [String: (cmd: String, desc: String?, ts: Date?)] = [:]   // tool_use id → запуск
        var tasks: [String: BgTask] = [:]
        var done: Set<String> = []
    }
    private var files: [String: FileState] = [:]
    private static let terminal: Set<String> = ["completed", "failed", "killed", "stopped", "error", "cancelled"]
    private static let idRe = try! NSRegularExpression(pattern: "<task-id>([A-Za-z0-9_-]+)</task-id>")
    private static let statusRe = try! NSRegularExpression(pattern: "<status>([a-z_]+)</status>")

    /// Повертає (усі відомі задачі файлу, завершені id)
    func scan(_ path: String) -> (tasks: [BgTask], done: Set<String>) {
        var st = files[path] ?? FileState()
        guard let fh = FileHandle(forReadingAtPath: path) else { return ([], []) }
        defer { try? fh.close() }
        let end = fh.seekToEndOfFile()
        if end < st.offset { st = FileState() }                       // файл переписано
        if end > st.offset {
            fh.seek(toFileOffset: st.offset)
            let data = fh.readData(ofLength: Int(end - st.offset))
            if let lastNL = data.lastIndex(of: 0x0A) {
                let chunk = data[data.startIndex...lastNL]
                st.offset += UInt64(chunk.count)
                for lineData in chunk.split(separator: 0x0A) {
                    let line = String(decoding: lineData, as: UTF8.self)
                    Self.handle(line, &st)
                }
            }
        }
        files[path] = st
        return (Array(st.tasks.values), st.done)
    }

    private static func handle(_ line: String, _ st: inout FileState) {
        let hasLaunch = line.contains("\"run_in_background\":true")
        let hasResult = line.contains("\"backgroundTaskId\"")
        let hasNote = line.contains("<task-id>")
        let hasStop = line.contains("\"TaskStop\"") || line.contains("\"KillShell\"") || line.contains("\"KillBash\"")
        guard hasLaunch || hasResult || hasNote || hasStop else { return }
        let ns = line as NSString
        let full = NSRange(location: 0, length: ns.length)

        if hasNote {
            let statuses = statusRe.matches(in: line, range: full).map { ns.substring(with: $0.range(at: 1)) }
            if statuses.contains(where: { terminal.contains($0) }) {
                for m in idRe.matches(in: line, range: full) { st.done.insert(ns.substring(with: m.range(at: 1))) }
            }
        }
        guard hasLaunch || hasResult || hasStop, let obj = jsonLine(line) else { return }
        let msg = obj["message"] as? [String: Any]
        let content = msg?["content"] as? [[String: Any]] ?? []
        let ts = (obj["timestamp"] as? String).flatMap { isoFormatter.date(from: $0) }
        for b in content {
            let type = b["type"] as? String
            if type == "tool_use", let input = b["input"] as? [String: Any] {
                let name = b["name"] as? String ?? ""
                if (input["run_in_background"] as? Bool) == true, let id = b["id"] as? String {
                    st.launches[id] = ((input["command"] as? String) ?? "", input["description"] as? String, ts)
                }
                if ["TaskStop", "KillShell", "KillBash"].contains(name),
                   let tid = (input["task_id"] ?? input["shell_id"] ?? input["bash_id"]) as? String {
                    st.done.insert(tid)
                }
            }
            if type == "tool_result", let tuid = b["tool_use_id"] as? String,
               let r = obj["toolUseResult"] as? [String: Any], let bid = r["backgroundTaskId"] as? String {
                let l = st.launches[tuid]
                let cmd = l?.cmd ?? ""
                let firstLine = cmd.split(separator: "\n").first.map(String.init) ?? cmd
                let title = (l?.desc).flatMap { $0.isEmpty ? nil : $0 } ?? firstLine
                st.tasks[bid] = BgTask(id: bid, title: title, command: cmd,
                                       startedAt: l?.ts ?? ts ?? Date())
            }
        }
    }
}

/// Знімок дерева процесів (ps), не частіше ніж раз на 3 с
final class ProcTable {
    private var stamp = Date.distantPast
    private var children: [Int32: [Int32]] = [:]
    private var commands: [Int32: String] = [:]
    private var cpu: [Int32: Double] = [:]

    private func refresh() {
        guard Date().timeIntervalSince(stamp) > 3 else { return }
        stamp = Date()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-axww", "-o", "pid=,ppid=,pcpu=,command="]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        var ch: [Int32: [Int32]] = [:], cm: [Int32: String] = [:], cu: [Int32: Double] = [:]
        for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let pid = Int32(parts[0]), let ppid = Int32(parts[1]) else { continue }
            ch[ppid, default: []].append(pid)
            cu[pid] = Double(parts[2]) ?? 0
            cm[pid] = String(parts[3])
        }
        children = ch
        commands = cm
        cpu = cu
    }

    /// Сумарний % CPU процесу і всіх його нащадків (команди, що їх запустив агент)
    func treeCPU(_ pid: Int32) -> Double {
        refresh()
        var total = 0.0, stack = [pid], seen = Set<Int32>()
        while let p = stack.popLast(), seen.insert(p).inserted {
            total += cpu[p] ?? 0
            stack.append(contentsOf: children[p] ?? [])
        }
        return total
    }

    static func norm(_ x: String) -> String {
        String(x.unicodeScalars.filter { !"'\"\\ \n\t".unicodeScalars.contains($0) })
    }

    /// Процеси CLI з такою назвою (і запущені через node: `node …/gemini`): pid, % CPU.
    /// Дочірні процеси того самого CLI не рахуються.
    func processes(named names: [String]) -> [(pid: Int32, cpu: Double)] {
        refresh()
        func base(_ x: Substring) -> String {
            var b = (String(x) as NSString).lastPathComponent
            for ext in [".js", ".mjs", ".cjs"] where b.hasSuffix(ext) { b = String(b.dropLast(ext.count)) }
            return b
        }
        var parent: [Int32: Int32] = [:]
        for (pp, kids) in children { for k in kids { parent[k] = pp } }
        let match = Set(commands.compactMap { pid, cmd -> Int32? in
            let argv = cmd.split(separator: " ", maxSplits: 2)
            guard let a0 = argv.first else { return nil }
            let b0 = base(a0)
            if names.contains(b0) { return pid }
            if (b0 == "node" || b0 == "bun"), argv.count > 1, names.contains(base(argv[1])) { return pid }
            return nil
        })
        return match.filter { !match.contains(parent[$0] ?? 0) }
            .map { ($0, cpu[$0] ?? 0) }.sorted { $0.0 < $1.0 }
    }

    /// Нормалізовані командні рядки всіх нащадків процесу
    func descendants(of root: Int32) -> [String] {
        refresh()
        var out: [String] = []
        var stack = children[root] ?? []
        var seen = Set<Int32>()
        while let p = stack.popLast(), out.count < 2000 {
            guard seen.insert(p).inserted else { continue }
            if let c = commands[p] { out.append(Self.norm(c)) }
            stack.append(contentsOf: children[p] ?? [])
        }
        return out
    }
}
