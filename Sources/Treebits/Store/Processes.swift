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

/// Інкрементально читає транскрипт і збирає фонові задачі Bash.
/// У фон команда потрапляє двома шляхами: tool_use Bash з input.run_in_background=true або
/// Claude Code сам переводить довгу команду у фон (після тайм-ауту, ⌃B). ID задачі — у
/// toolUseResult.backgroundTaskId (головний агент) або лише в тексті tool_result (саб-агенти:
/// «Command running in background with ID: X», «Command was moved to the background (ID: X)»).
/// Завершення — <task-notification> з <task-id>, <status> (completed/failed/killed/stopped)
/// і «exit code N» у <summary>, або виклик TaskStop/KillShell з task_id/shell_id.
final class BgScanner {
    private struct Launch { let cmd: String; let desc: String?; let ts: Date? }
    private struct FileState {
        var offset: UInt64 = 0
        var launches: [String: Launch] = [:]       // tool_use id → останні запуски Bash
        var order: [String] = []                   // порядок запусків, щоб тримати лише останні
        var tasks: [String: BgTask] = [:]
        var ends: [String: BgEnd] = [:]
    }
    private var files: [String: FileState] = [:]
    private static let maxLaunches = 64
    static let terminal: Set<String> = ["completed", "failed", "killed", "stopped", "error", "cancelled"]
    private static let idRe = try! NSRegularExpression(pattern: "<task-id>([A-Za-z0-9_-]+)</task-id>")
    private static let statusRe = try! NSRegularExpression(pattern: "<status>([a-z_]+)</status>")
    private static let exitRe = try! NSRegularExpression(pattern: "exit code (-?[0-9]+)")
    private static let startedRe = try! NSRegularExpression(pattern: "^Command running in background with ID: ([A-Za-z0-9_-]+)")
    private static let movedRe = try! NSRegularExpression(pattern: "Command was moved to the background \\(ID: ([A-Za-z0-9_-]+)\\)")
    private static let outputRe = try! NSRegularExpression(pattern: "Output is being written to: (/\\S+?\\.output)")

    /// Повертає (усі відомі задачі файлу, завершені задачі)
    func scan(_ path: String) -> (tasks: [BgTask], ends: [String: BgEnd]) {
        var st = files[path] ?? FileState()
        guard let fh = FileHandle(forReadingAtPath: path) else { return ([], [:]) }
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
        return (Array(st.tasks.values), st.ends)
    }

    private static func first(_ re: NSRegularExpression, _ text: String) -> String? {
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// ID фонової задачі і файл виводу з тексту tool_result (рядок або масив блоків text)
    static func bgIdInText(_ content: Any?) -> (id: String, output: String?)? {
        let text: String
        if let s = content as? String { text = s }
        else if let arr = content as? [[String: Any]] { text = arr.compactMap { $0["text"] as? String }.joined(separator: "\n") }
        else { return nil }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let m = startedRe.firstMatch(in: text, range: full) ?? movedRe.matches(in: text, range: full).last
        else { return nil }
        // файл виводу — з того самого повідомлення про фон, а не з виводу команди
        return (ns.substring(with: m.range(at: 1)), first(outputRe, ns.substring(from: m.range.location)))
    }

    private static func handle(_ line: String, _ st: inout FileState) {
        let hasLaunch = line.contains("\"name\":\"Bash\"")
        let hasResult = line.contains("\"backgroundTaskId\"") || line.contains("in background with ID: ")
            || line.contains("moved to the background (ID: ")
        let hasNote = line.contains("<task-id>")
        let hasStop = line.contains("\"TaskStop\"") || line.contains("\"KillShell\"") || line.contains("\"KillBash\"")
        guard hasLaunch || hasResult || hasNote || hasStop, let obj = jsonLine(line) else { return }
        let ts = (obj["timestamp"] as? String).flatMap { isoFormatter.date(from: $0) }

        if hasNote {
            // кожне <task-notification> окремо: id, статус і код виходу належать одній задачі
            for block in line.components(separatedBy: "<task-notification>").dropFirst() {
                guard let id = first(idRe, block), let status = first(statusRe, block),
                      terminal.contains(status), st.ends[id] == nil else { continue }
                st.ends[id] = BgEnd(status: status, exitCode: first(exitRe, block).flatMap { Int($0) }, at: ts)
            }
        }
        guard hasLaunch || hasResult || hasStop else { return }
        let msg = obj["message"] as? [String: Any]
        let content = msg?["content"] as? [[String: Any]] ?? []
        for b in content {
            let type = b["type"] as? String
            if type == "tool_use", let input = b["input"] as? [String: Any] {
                let name = b["name"] as? String ?? ""
                // будь-який Bash може опинитися у фоні — пам'ятаємо останні запуски
                if name == "Bash", let id = b["id"] as? String, st.launches[id] == nil {
                    st.launches[id] = Launch(cmd: (input["command"] as? String) ?? "",
                                             desc: input["description"] as? String, ts: ts)
                    st.order.append(id)
                    if st.order.count > maxLaunches { st.launches[st.order.removeFirst()] = nil }
                }
                if ["TaskStop", "KillShell", "KillBash"].contains(name),
                   let tid = (input["task_id"] ?? input["shell_id"] ?? input["bash_id"]) as? String,
                   st.ends[tid] == nil {
                    st.ends[tid] = BgEnd(status: "killed", exitCode: nil, at: ts)
                }
            }
            if type == "tool_result", let tuid = b["tool_use_id"] as? String {
                let found: (id: String, output: String?)?
                if let r = obj["toolUseResult"] as? [String: Any] {
                    found = (r["backgroundTaskId"] as? String).map { ($0, r["backgroundOutputPath"] as? String) }
                } else if st.launches[tuid] != nil {             // саб-агенти: toolUseResult немає
                    found = bgIdInText(b["content"])
                } else { found = nil }
                guard let (bid, output) = found else { continue }
                let l = st.launches[tuid]
                let cmd = l?.cmd ?? ""
                let firstLine = cmd.split(separator: "\n").first.map(String.init) ?? cmd
                let title = (l?.desc).flatMap { $0.isEmpty ? nil : $0 } ?? firstLine
                st.tasks[bid] = BgTask(id: bid, title: title, command: cmd,
                                       startedAt: l?.ts ?? ts ?? Date(), outputPath: output)
            }
        }
    }
}

private let ansiRe = try! NSRegularExpression(pattern: "\u{1B}(\\[[0-9;?]*[ -/]*[@-~]|\\][^\u{07}\u{1B}]*(\u{07}|\u{1B}\\\\)|[@-Z\\\\-_])")

/// Останній непорожній рядок виводу фонової задачі: читає лише кінець файлу,
/// прибирає ANSI-коди, а з рядка прогресу (\r) бере останній стан.
func lastOutputLine(_ path: String?, maxBytes: UInt64 = 8192) -> String? {
    guard let p = path, let fh = FileHandle(forReadingAtPath: p) else { return nil }
    defer { try? fh.close() }
    let end = fh.seekToEndOfFile()
    fh.seek(toFileOffset: end > maxBytes ? end - maxBytes : 0)
    return lastLine(of: String(decoding: fh.readDataToEndOfFile(), as: UTF8.self))
}

func lastLine(of raw: String) -> String? {
    let ns = raw as NSString
    let text = ansiRe.stringByReplacingMatches(in: raw, range: NSRange(location: 0, length: ns.length), withTemplate: "")
    for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
        let state = line.split(separator: "\r").reversed()
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        if let s = state { return String(s.prefix(200)) }
    }
    return nil
}

/// Знімок дерева процесів (ps), не частіше ніж раз на 3 с
final class ProcTable {
    private var stamp = Date.distantPast
    private var children: [Int32: [Int32]] = [:]
    private var commands: [Int32: String] = [:]
    private var cpu: [Int32: Double] = [:]

    private func refresh(force: Bool = false) {
        guard force || Date().timeIntervalSince(stamp) > 3 else { return }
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

    /// pid усіх нащадків процесу — за свіжим знімком (для заморожування й розморожування)
    func descendantPids(of root: Int32) -> [Int32] {
        refresh(force: true)
        var out: [Int32] = []
        var stack = children[root] ?? []
        var seen = Set<Int32>()
        while let p = stack.popLast(), out.count < 2000 {
            guard seen.insert(p).inserted else { continue }
            out.append(p)
            stack.append(contentsOf: children[p] ?? [])
        }
        return out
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
