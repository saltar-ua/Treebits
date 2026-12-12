// Treebits — Store

import AppKit
import SwiftUI
import Darwin
import UserNotifications
import AVFoundation
import Carbon
import ServiceManagement

final class Store: ObservableObject {
    @Published private(set) var sessions: [Session] = []
    private var acked: [String: Date] = [:]
    private var agentCache: [String: AgentFileInfo] = [:]
    private var agentCacheTime: [String: Date] = [:]
    private let bgScanner = BgScanner()
    let procs = ProcTable()
    private let desktop = DesktopSessions()
    private var stalled: Set<String> = []
    @Published private(set) var restoring: Set<String> = []
    @Published private(set) var restoreFailed: Set<String> = []

    var errored: [Session] { sessions.filter { $0.apiError != nil } }
    var hasErrors: Bool { sessions.contains { $0.apiError != nil } }

    func restore(_ s: Session) {
        guard !restoring.contains(s.id) else { return }
        restoring.insert(s.id)
        restoreFailed.remove(s.id)
        Restorer.restore(s) { [weak self] ok in
            self?.finishRestore(s.id, ok: ok)
        }
    }

    private func finishRestore(_ id: String, ok: Bool) {
        if ok {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in self?.restoring.remove(id) }
        } else {
            restoring.remove(id)
            restoreFailed.insert(id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.restoreFailed.remove(id) }
        }
    }

    func restoreAll() {
        let list = errored.filter { !restoring.contains($0.id) }
        guard !list.isEmpty else { return }
        func next(_ rest: ArraySlice<Session>) {
            guard let s = rest.first else { return }
            restoring.insert(s.id)
            restoreFailed.remove(s.id)
            Restorer.restore(s) { [weak self] ok in
                self?.finishRestore(s.id, ok: ok)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { next(rest.dropFirst()) }
            }
        }
        next(list[...])
    }

    private func agentInfo(_ url: URL) -> AgentFileInfo? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.uint64Value ?? 0
        let mtime = attrs?[.modificationDate] as? Date ?? .distantPast
        let metaPath = url.deletingPathExtension().appendingPathExtension("meta.json").path
        let metaM = (try? FileManager.default.attributesOfItem(atPath: metaPath))?[.modificationDate] as? Date
        if let c = agentCache[url.path], c.size == size, c.mtime == mtime,
           metaM == nil || metaM! <= (agentCacheTime[url.path] ?? .distantPast) { return c }
        agentCacheTime[url.path] = Date()
        let info = parseAgentFile(url)
        agentCache[url.path] = info
        return info
    }

    /// Саб-агенти сесії: транскрипти <session>/subagents/*.jsonl (або старий формат agent-*.jsonl поруч)
    /// + запуски Task/Agent, записані хуком (з них беремо опис).
    private func loadSubagents(sessionId: String, transcript: String?, launches: [[String: Any]], now: Date) -> [SubAgent] {
        guard let t = transcript, t.hasSuffix(".jsonl") else { return [] }
        let fm = FileManager.default
        var files: [(URL, Bool)] = []                                   // (файл, старий формат)
        let subDir = URL(fileURLWithPath: String(t.dropLast(6)))
        if let en = fm.enumerator(at: subDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for case let url as URL in en where url.pathExtension == "jsonl" { files.append((url, false)) }
        }
        let projDir = URL(fileURLWithPath: t).deletingLastPathComponent()
        if let items = try? fm.contentsOfDirectory(at: projDir, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for url in items where url.lastPathComponent.hasPrefix("agent-") && url.pathExtension == "jsonl" {
                let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if now.timeIntervalSince(m) < 6 * 3600 { files.append((url, true)) }
            }
        }

        func norm(_ x: String) -> String {
            String(x.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        }
        var used = Set<Int>()
        var seenToolUse = Set<String>()
        var result: [SubAgent] = []
        for (url, legacy) in files.prefix(200) {
            guard let info = agentInfo(url) else { continue }
            if legacy && info.sessionId != sessionId { continue }
            if let tid = info.toolUseId {                              // одна й та сама задача — один рядок
                if seenToolUse.contains(tid) { continue }
                seenToolUse.insert(tid)
            }
            let p = norm(info.prompt)
            let idx = launches.indices.first { i in
                !used.contains(i) && info.toolUseId != nil && (launches[i]["id"] as? String) == info.toolUseId
            } ?? launches.indices.first { i in
                !used.contains(i) && !p.isEmpty && norm(launches[i]["prompt"] as? String ?? "") == p
            }
            if let i = idx { used.insert(i) }
            let launch = idx.map { launches[$0] }
            let desc = (launch?["description"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? info.metaDescription
            let type = (launch?["type"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? info.metaType
            let age = now.timeIntervalSince(info.mtime)
            let ended = info.finished || info.handedBack
            let running = !ended && (age < 20 || (!(info.endedWithText) && age < 10 * 60))
            // без промпту, без опису і без запуску — уривок/продовження іншого агента, окремо не показуємо
            if p.isEmpty && desc == nil && launch == nil && !running { continue }
            if !running && age > 30 * 60 { continue }                // давно завершені не показуємо
            let fallbackTitle = info.prompt.replacingOccurrences(of: "\n", with: " ")
            result.append(SubAgent(
                id: url.path,
                title: desc ?? (fallbackTitle.isEmpty ? (type ?? L("саб-агент")) : String(fallbackTitle.prefix(80))),
                type: type,
                model: shortModel(info.model),
                running: running,
                activity: info.activity,
                startedAt: info.firstTS ?? (launch?["started_at"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? info.mtime,
                updatedAt: info.mtime,
                lastAt: info.lastTS,
                tokens: info.tokens
            ))
        }
        // Щойно запущені, для яких ще немає транскрипту
        for (i, l) in launches.enumerated() where !used.contains(i) {
            guard let started = l["started_at"] as? Double else { continue }
            let d = Date(timeIntervalSince1970: started)
            if now.timeIntervalSince(d) < 60 {
                let desc = (l["description"] as? String) ?? ""
                result.append(SubAgent(id: (l["id"] as? String) ?? "\(started)", title: desc.isEmpty ? L("саб-агент") : desc,
                                       type: l["type"] as? String, running: true, activity: L("Запускається…"),
                                       startedAt: d, updatedAt: d))
            }
        }
        let runningOnes = result.filter { $0.running }.sorted { $0.startedAt < $1.startedAt }
        let doneOnes = result.filter { !$0.running }.sorted { $0.updatedAt > $1.updatedAt }
        return runningOnes + doneOnes
    }
    private var timer: Timer?
    var onChange: (() -> Void)?

    /// Для превʼю й знімків оформлення: задані сесії, без читання диска й без таймера
    init(preview: [Session]) {
        sessions = preview
    }

    init() {
        reload()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.reload() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// «Чекає хмару» рахується разом із «В роботі»
    /// «Чекає хмару» рахується разом із неактивними (сірий лічильник)
    /// «Чекає хмару» й «На паузі» рахуються в сірому лічильнику
    func count(_ st: LightState) -> Int { sessions.filter { $0.display == st || (st == .idle && ($0.display == .cloud || $0.display == .paused)) }.count }
    func count(_ st: LightState, _ v: Vendor) -> Int {
        sessions.filter { $0.vendor == v && ($0.display == st || (st == .idle && ($0.display == .cloud || $0.display == .paused))) }.count
    }
    func onlyCloud(_ v: Vendor) -> Bool { sessions.contains { $0.vendor == v && $0.display == .cloud } }

    /// Корпуси в стовпчику: Claude завжди, інші — якщо в них є сесії
    var vendors: [Vendor] {
        let present = Set(sessions.map { $0.vendor })
        return Vendor.allCases.filter { $0 == .claude || present.contains($0) }
    }

    func reload() {
        stalled = []
        let fm = FileManager.default
        try? fm.createDirectory(at: sessionsDir, withIntermediateDirectories: true)
        let files = (try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil)) ?? []
        let now = Date()
        var result: [Session] = []

        for url in files where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let id = d["session_id"] as? String else { continue }
            let pid = Int32((d["claude_pid"] as? Int) ?? 0)
            let updated = Date(timeIntervalSince1970: (d["updated_at"] as? Double) ?? 0)

            if pid > 0 && !isAlive(pid) {
                if now.timeIntervalSince(updated) > 5 { try? fm.removeItem(at: url) }
                continue
            }
            if pid <= 0 && now.timeIntervalSince(updated) > 12 * 3600 { continue }
            // Сесію лише відкрили/підвантажили (напр. Claude Desktop тримає її фоновим процесом з --resume),
            // але жодного запиту в ній не було — це не «неактивна сесія», а привид. Не показуємо.
            if (d["state"] as? String ?? "idle") == "idle", (d["last_prompt"] as? String) == nil,
               (d["did_work"] as? Bool) != true,
               now.timeIntervalSince(updated) > 120 || (d["cwd"] as? String ?? "").isEmpty { continue }

            let raw = d["state"] as? String ?? "idle"
            let state = LightState(rawValue: raw) ?? (raw == "question" ? .blocked : .idle)
            let vendor = Vendor(rawValue: d["vendor"] as? String ?? "claude") ?? .claude
            let isClaude = vendor == .claude
            // Cursor живе довго і тримає всі розмови: давно затихлі не показуємо
            // Розмова Cursor без жодного промпту — це саб-агент (інструмент Task) або порожній чат:
            // він має свій conversation_id, але робота вже видна в батьківській розмові
            if vendor == .cursor, (d["last_prompt"] as? String) == nil, (d["first_prompt"] as? String) == nil { continue }
            if !vendor.oneSessionPerProcess && raw != "working" && raw != "blocked"
                && now.timeIntervalSince(updated) > 3 * 3600 { continue }

            var s = Session(
                id: id,
                cwd: d["cwd"] as? String ?? "",
                state: state,
                updatedAt: updated,
                lastPrompt: d["last_prompt"] as? String,
                question: d["question"] as? String,
                pending: d["pending"] as? Int ?? 0,
                pid: pid,
                tty: d["tty"] as? String,
                termProgram: d["term_program"] as? String,
                transcriptPath: d["transcript_path"] as? String,
                title: d["title"] as? String,
                firstPrompt: d["first_prompt"] as? String,
                taskStartedAt: (d["task_started_at"] as? Double).map { Date(timeIntervalSince1970: $0) },
                stateSince: (d["state_since"] as? Double).map { Date(timeIntervalSince1970: $0) },
                taskDuration: d["task_duration"] as? Double,
                contextTokens: d["context_tokens"] as? Int ?? 0,
                outputTokens: d["tokens_out"] as? Int ?? 0,
                branch: gitBranch(d["cwd"] as? String ?? ""),
                activity: d["activity"] as? String,
                currentTodo: d["current_todo"] as? String,
                lastDoneTodo: d["last_done_todo"] as? String,
                subagentActivity: isClaude ? subagentActivity(d["transcript_path"] as? String) : nil
            )
            s.vendor = vendor
            s.remote = d["remote"] as? Bool ?? false
            s.awaitingCloud = d["awaiting_cloud"] as? Bool ?? false
            if isClaude {                         // пауза й стоп з Treebits
                let c = readControl(id)
                s.control = sessionControl(c, hookState: state)
                s.pausedAgents = Set((c["agents"] as? [String: String] ?? [:]).filter { $0.value == "pause" }.keys)
                s.agentsStopped = Set(d["paused_agents"] as? [String] ?? [])
                s.pausedAt = (d["paused_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
            }
            if isClaude {                         // транскрипти у форматі Claude Code
                s.subagents = loadSubagents(sessionId: id, transcript: s.transcriptPath,
                                            launches: d["subagents"] as? [[String: Any]] ?? [], now: now)
                attachBackground(&s, now: now)
                if s.state != .blocked { s.apiError = apiErrorInTranscript(s.transcriptPath) }
                s.model = shortModel(d["model"] as? String)
            } else {
                s.model = shortModel(d["model"] as? String) ?? (d["model"] as? String)
            }
            let rawModel = (d["model"] as? String ?? "").lowercased()
            let window = (rawModel.contains("1m") || s.contextTokens > 200_000) ? 1_000_000 : 200_000
            s.contextPct = Int((Double(s.contextTokens) / Double(window) * 100).rounded())
            // сесію архівували в Claude Desktop — прибираємо
            if isClaude, desktop.record(cliSessionId: id)?.archived == true { continue }
            s.display = displayState(s, now: now)
            s.stalled = stalled.contains(s.id) && s.display == .idle
            result.append(s)
        }

        // Один процес CLI — одна сесія: після /clear чи /resume старий файл лишається з тим самим pid.
        // Cursor (і Grok) тримають усі розмови в одному процесі — їх не чіпаємо.
        var newestByPid: [String: Session] = [:]
        func pidKey(_ s: Session) -> String { "\(s.vendor.rawValue):\(s.pid)" }
        for s in result where s.pid > 0 && s.vendor.oneSessionPerProcess {
            if let cur = newestByPid[pidKey(s)], cur.updatedAt >= s.updatedAt { continue }
            newestByPid[pidKey(s)] = s
        }
        result = result.filter { s in
            guard s.pid > 0, s.vendor.oneSessionPerProcess, let keep = newestByPid[pidKey(s)], keep.id != s.id else { return true }
            try? fm.removeItem(at: sessionsDir.appendingPathComponent("\(s.id).json"))
            return false
        }

        // Агент запущений, але хуків від нього ще не було (або їх немає, як у Grok):
        // показуємо його процеси — «в роботі», якщо процес вантажить процесор
        for (v, names) in [(Vendor.codex, ["codex"]), (.cursor, ["cursor-agent"]), (.gemini, ["gemini"]), (.grok, ["grok"])]
        where !result.contains(where: { $0.vendor == v }) {
            for p in procs.processes(named: names) {
                var g = Session(id: "\(v.rawValue)-proc-\(p.pid)", cwd: "", state: p.cpu > 3 ? .working : .idle,
                                updatedAt: now, lastPrompt: nil, question: nil, pending: 0, pid: p.pid, tty: nil,
                                termProgram: nil, transcriptPath: nil, title: L("процес %@", "\(names[0])"), firstPrompt: nil,
                                taskStartedAt: nil, stateSince: nil, taskDuration: nil, contextTokens: 0, outputTokens: 0,
                                branch: nil, activity: p.cpu > 3 ? L("Працює") : nil, currentTodo: nil, lastDoneTodo: nil,
                                subagentActivity: nil)
                g.vendor = v
                g.display = g.state
                result.append(g)
            }
        }

        autoAcknowledgeFocused(&result)

        result.sort {
            $0.display.rank != $1.display.rank ? $0.display.rank > $1.display.rank : $0.updatedAt > $1.updatedAt
        }
        if result != sessions { sessions = result }
        onChange?()
    }

    /// Фонові процеси головного агента і саб-агентів: живі й щойно завершені (з результатом).
    /// Процес саб-агента може пережити його самого: тоді задача переходить під сесію,
    /// бо рядок завершеного саб-агента згорнутий у «Готово» або вже прибраний зі списку.
    private func attachBackground(_ s: inout Session, now: Date) {
        var lists: [(owner: Int, tasks: [BgTask])] = []                  // -1 — головний агент
        var ends: [String: BgEnd] = [:]
        func add(_ path: String, _ owner: Int) {
            let r = bgScanner.scan(path)
            lists.append((owner, r.tasks))
            ends.merge(r.ends) { old, _ in old }
        }
        if let t = s.transcriptPath { add(t, -1) }
        var scanned = Set<String>()
        for (i, a) in s.subagents.enumerated() where a.id.hasSuffix(".jsonl") {
            scanned.insert((a.id as NSString).lastPathComponent)
            add(a.id, a.running ? i : -1)
        }
        // саб-агенти, яких уже немає у списку (завершились давно), але їхні процеси могли лишитися
        if let t = s.transcriptPath, t.hasSuffix(".jsonl") {
            let dir = URL(fileURLWithPath: String(t.dropLast(6))).appendingPathComponent("subagents")
            let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for url in items where url.pathExtension == "jsonl" && !scanned.contains(url.lastPathComponent) {
                let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                guard now.timeIntervalSince(m) < 6 * 3600 else { continue }
                add(url.path, -1)
            }
        }
        guard lists.contains(where: { !$0.tasks.isEmpty }) else { return }
        let alive = s.pid > 0 ? procs.descendants(of: s.pid) : nil
        func running(_ t: BgTask) -> Bool {
            if let alive = alive {
                let key = String(ProcTable.norm(t.command).prefix(80))
                return !key.isEmpty && alive.contains { $0.contains(key) }
            }
            return now.timeIntervalSince(t.startedAt) < 6 * 3600
        }
        func show(_ tasks: [BgTask]) -> [BgTask] {
            Background.visible(tasks, ends: ends, now: now, alive: running).map { t in
                var t = t
                t.lastLine = lastOutputLine(t.outputPath)
                return t
            }
        }
        var own: [BgTask] = []
        for (owner, tasks) in lists {
            if owner < 0 { own += tasks } else { s.subagents[owner].bg = show(tasks) }
        }
        var seen = Set<String>()
        s.bg = show(own.filter { seen.insert($0.id).inserted })
        s.awaitedBg = Background.awaited(s.bg + s.subagents.flatMap { $0.bg },
                                         taskStartedAt: s.taskStartedAt, now: now)
    }

    private func displayState(_ s: Session, now: Date) -> LightState {
        let d = baseDisplay(s, now: now)
        // сесія спитала людину через хмарну розмову і чекає відповіді звідти
        let rec = s.vendor == .claude ? desktop.record(cliSessionId: s.id) : nil
        if (s.remote || rec?.remote == true) && s.apiError == nil && (d == .done || d == .info), isAlive(s.pid),
           acked[s.id].map({ $0 < s.updatedAt }) ?? true {
            if rec?.archived == true { return .idle }
            let asked = s.awaitingCloud || rec?.awaitingPerson == true
            let fresh = now.timeIntervalSince(rec?.lastUserFrame ?? s.updatedAt) < 30 * 60   // запобіжник
            if asked { return fresh ? .cloud : .idle }
        }
        return d
    }

    private func baseDisplay(_ s: Session, now: Date) -> LightState {
        switch s.control {
        case .paused, .stopped: return .paused
        case .pausing, .none: break
        }
        if s.state == .blocked { return .blocked }
        if s.apiError != nil { return .idle }                     // обрив мережі / помилка API — сірий
        // Саб-агенти чи фонові процеси поточної задачі ще працюють — синій, навіть якщо головний
        // агент уже зупинився: коли процес завершиться, Claude отримає результат і продовжить
        // (лише якщо саб-агент діяв уже після останньої події головного: інакше все вже скінчилось)
        let subRecent = (s.subagentActivity.map { now.timeIntervalSince($0) < 90 && $0 > s.updatedAt } ?? false)
            || s.subagents.contains { $0.running }
        if Background.keepsWorking(state: s.state, question: s.question, waiting: s.waitingBg) { return .working }
        let lastSign = max(s.updatedAt, s.subagentActivity ?? .distantPast)
        let pendingAlive = s.pending > 0 && now.timeIntervalSince(lastSign) < 15 * 60
        if s.state != .info && (subRecent || (s.state == .working && pendingAlive)) { return .working }

        if let a = acked[s.id], a >= s.updatedAt { return .idle }
        // запобіжник: 5 хв без подій від хуків, транскрипт не змінювався, процес і його команди не вантажать CPU
        if s.state == .working, s.pid > 0, !s.id.contains("-proc-"), now.timeIntervalSince(s.updatedAt) > 5 * 60,
           now.timeIntervalSince(Power.shared.lastWake) > 3 * 60,          // після сну Mac даємо агентам оговтатись
           now.timeIntervalSince(fileMTime(s.transcriptPath) ?? s.updatedAt) > 5 * 60,
           procs.treeCPU(s.pid) < 1 {
            stalled.insert(s.id)
            return .idle
        }
        if s.vendor == .claude, s.state == .working, let t = s.transcriptPath, interruptedInTranscript(t, after: s.updatedAt) { return .idle }
        // інші агенти не завжди повідомляють про переривання: довго без подій — неактивна
        if s.vendor != .claude, !s.id.contains("-proc-"), s.state == .working, now.timeIntervalSince(s.updatedAt) > 30 * 60 { return .idle }
        // «Готово» і «В чаті» тримаються, доки ти не відкриєш сесію чи не клікнеш по рядку
        // (або доки не прийде новий промпт). Сліпого таймера більше немає.
        return s.state
    }

    private var prevFocused: Set<String> = []

    /// Зелений гасне в момент, коли ти ВІДКРИВАЄШ сесію (вкладка Terminal/iTerm з її tty або її вікно
    /// в іншому застосунку виходить на передній план). Якщо сесія стала зеленою, поки ти вже дивишся
    /// на неї, — лишається зеленою, доки не клікнеш або не повернешся до неї знову.
    private func autoAcknowledgeFocused(_ list: inout [Session]) {
        var focused: Set<String> = []
        if !list.isEmpty,
           let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            let bid = front.bundleIdentifier ?? ""
            var frontTTY: String?
            if bid == "com.apple.Terminal" {
                frontTTY = TerminalFocus.eval("tell application \"Terminal\" to get tty of selected tab of front window")
            } else if bid == "com.googlecode.iterm2" {
                frontTTY = TerminalFocus.eval("tell application \"iTerm2\" to get tty of current session of current window")
            }
            if let ft = frontTTY {
                for s in list where s.tty == ft { focused.insert(s.id) }
            }
            if frontTTY == nil || focused.isEmpty {
                let inApp = list.filter { s in
                    s.pid > 0 && TerminalFocus.guiAncestor(of: s.pid)?.processIdentifier == front.processIdentifier
                }
                if !inApp.isEmpty {
                    if let win = TerminalFocus.focusedWindow(of: front) {
                        let matched = inApp.filter { TerminalFocus.windowMatches(win, $0) }
                        (matched.isEmpty ? inApp : matched).forEach { focused.insert($0.id) }
                    } else {
                        inApp.forEach { focused.insert($0.id) }
                    }
                }
            }
        }
        let newly = focused.subtracting(prevFocused)
        prevFocused = focused
        for i in list.indices where newly.contains(list[i].id) && (list[i].display == .done || list[i].display == .info || list[i].display == .cloud) {
            acked[list[i].id] = list[i].updatedAt
            list[i].display = .idle
        }
    }

    func acknowledge(_ s: Session) {
        acked[s.id] = s.updatedAt
        reload()
    }

    func open(_ s: Session) {
        if s.display == .done || s.display == .info || s.display == .cloud { acknowledge(s) }
        TerminalFocus.focus(s)
    }
}
