import AppKit
import Combine
import CoreServices

/// Claude Code ve Codex oturumları: hangisi çalışıyor, hangisi bitti ve seni bekliyor.
/// Liste için durum ve başlık bilgisi okunur. Konuşma içeriği yalnız seçilen oturumda açılır, saklanmaz ve gönderilmez.
@MainActor
final class AgentWatch: ObservableObject {
    enum Tool: String, Sendable { case claude = "Claude", codex = "Codex" }
    enum Status: Equatable { case working, waiting, idle }

    struct Session: Identifiable, Equatable {
        let id: String          // durum dosyasının yolu
        let tool: Tool
        let pid: pid_t?
        let folder: String
        /// Claude'un oturuma verdiği ad ("Paylaşılan YouTube videosu"); yoksa klasör.
        var title: String?
        var claudeLogPath: String?
        var logPath: String? { tool == .codex ? id : claudeLogPath }
        var name: String { title ?? (folder.isEmpty || folder == "~" ? L("%@ oturumu", tool.rawValue) : folder) }
        var status: Status
        /// Bu duruma geçtiği an.
        var since: Date
    }

    @Published private(set) var sessions: [Session] = []
    /// Bitti ya da soru sordu, daha bakılmadı.
    @Published private(set) var unseen: Session? {
        didSet { scheduleUnseenExpiry() }
    }
    /// "Bitti" tiki bakılmasa da bu kadar sonra kalkar; soru işareti cevap verilene kadar kalır.
    static let doneTickSeconds: TimeInterval = 60
    private var unseenExpiry: DispatchWorkItem?
    var onAttention: ((Session) -> Void)?
    let logChanges = PassthroughSubject<[String], Never>()

    var working: [Session] { sessions.filter { $0.status == .working } }

    /// Claude Code ya da Codex bu Mac'te kullanılmış mı (yoksa sekmesi hiç çıkmaz)?
    nonisolated static let installed = [
        claudeConfig.appendingPathComponent("projects"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
    ].contains { FileManager.default.fileExists(atPath: $0.path) }

    nonisolated private static var claudeConfig: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let custom = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
        return (custom ?? home.appendingPathComponent(".claude")).resolvingSymlinksInPath()
    }

    private var stream: FSEventStreamRef?
    private var timer: Timer?
    private var nextRead = 0
    private var latestRead: [String: Int] = [:]
    private var watchGeneration = 0
    private let claudeDir: URL
    private let codexDir: URL

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        claudeDir = Self.claudeConfig.appendingPathComponent("sessions")
        codexDir = home.appendingPathComponent(".codex/sessions")
    }

    func setEnabled(_ on: Bool) {
        guard on != (stream != nil) else { return }
        if on { start() } else { stop() }
    }

    private func start() {
        // Üst klasörler izlenir: sessions klasörü sonradan oluşsa da yakalanır.
        let roots = [claudeDir, codexDir].map { $0.deletingLastPathComponent().path }.filter { FileManager.default.fileExists(atPath: $0) }
        guard !roots.isEmpty else { return }
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
        guard let s = FSEventStreamCreate(nil, { _, info, _, paths, _, _ in
            guard let info, let list = unsafeBitCast(paths, to: NSArray.self) as? [String] else { return }
            let me = Unmanaged<AgentWatch>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { me.changed(list) }
        }, &ctx, roots as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.5, FSEventStreamCreateFlags(flags)) else { return }
        FSEventStreamSetDispatchQueue(s, .main)
        FSEventStreamStart(s)
        stream = s
        watchGeneration += 1
        let generation = watchGeneration
        let claudeDir = self.claudeDir, codexDir = self.codexDir
        Task.detached(priority: .utility) { [weak self] in
            let found = Self.recentPaths(claudeDir: claudeDir, codexDir: codexDir)
            await MainActor.run { [weak self] in
                guard let self, self.stream != nil, self.watchGeneration == generation else { return }
                self.changed(found)
            }
        }
    }

    nonisolated private static func recentPaths(claudeDir: URL, codexDir: URL) -> [String] {
        let recent = Date().addingTimeInterval(-600)
        let claude = (try? FileManager.default.contentsOfDirectory(at: claudeDir, includingPropertiesForKeys: nil)) ?? []
        var paths = claude.map(\.path)
        if let codex = FileManager.default.enumerator(at: codexDir, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for case let url as URL in codex where url.pathExtension == "jsonl" {
                let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                if let date, date > recent { paths.append(url.path) }
            }
        }
        return paths
    }

    private func stop() {
        if let s = stream { FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s) }
        stream = nil
        timer?.invalidate(); timer = nil
        latestRead.removeAll()
        sessions = []; unseen = nil
    }

    func markSeen() { if unseen != nil { unseen = nil } }

    private func scheduleUnseenExpiry() {
        unseenExpiry?.cancel()
        unseenExpiry = nil
        guard let s = unseen, s.status != .waiting else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { if self?.unseen?.id == s.id { self?.unseen = nil } }
        }
        unseenExpiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.doneTickSeconds, execute: work)
    }

    private func changed(_ paths: [String]) {
        logChanges.send(paths)
        let mine = Set(paths).filter {
            ($0.hasPrefix(claudeDir.path + "/") && $0.hasSuffix(".json")) || ($0.hasPrefix(codexDir.path + "/") && $0.hasSuffix(".jsonl"))
        }
        guard !mine.isEmpty else { return }
        nextRead += 1
        let sequence = nextRead
        for path in mine { latestRead[path] = sequence }
        Task.detached(priority: .utility) {
            let read = mine.map { ($0, $0.hasSuffix(".json") ? Self.readClaude($0) : Self.readCodex($0)) }
            await MainActor.run {
                for (path, session) in read where self.latestRead[path] == sequence {
                    self.latestRead.removeValue(forKey: path)
                    self.merge(path, session)
                }
            }
        }
    }

    private func merge(_ path: String, _ new: Session?) {
        guard stream != nil else { return }
        let i = sessions.firstIndex { $0.id == path }
        guard var new else {
            if let i { sessions.remove(at: i) }
            if unseen?.id == path { unseen = nil }
            return schedule()
        }
        if let i {
            let old = sessions[i]
            if old.status == new.status { new.since = old.since }
            if old != new { sessions[i] = new }
            if Self.needsAttention(old: old, new: new, now: Date()) {
                unseen = new
                onAttention?(new)
            } else if unseen?.id == path, new.status == .working || (unseen?.status == .waiting && new.status != .waiting) {
                unseen = nil
            }
        } else {
            sessions.append(new)
        }
        sessions.sort { ($0.status == .working ? 0 : 1, $1.since) < ($1.status == .working ? 0 : 1, $0.since) }
        schedule()
    }

    /// Kısa cevaplarda rahatsız etme: en az 15 sn çalışıp durduysa ya da soru soruyorsa haber ver.
    nonisolated static func needsAttention(old: Session, new: Session, now: Date) -> Bool {
        guard old.status == .working else { return false }
        return new.status == .waiting || (new.status == .idle && now.timeIntervalSince(old.since) >= 15)
    }

    /// Çöken ya da kapatılan oturum dosyasını güncellemez; yalnız çalışan varken ara sıra yokla.
    private func schedule() {
        guard !working.isEmpty else { timer?.invalidate(); timer = nil; return }
        guard timer == nil else { return }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.prune() }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func prune() {
        sessions.removeAll { s in
            if let pid = s.pid { return !Self.alive(pid) }
            let m = (try? FileManager.default.attributesOfItem(atPath: s.id))?[.modificationDate] as? Date
            return Date().timeIntervalSince(m ?? .distantPast) > 900
        }
        schedule()
    }

    // MARK: Okuma

    nonisolated private static func alive(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

    nonisolated private static func readClaude(_ path: String) -> Session? {
        guard let d = FileManager.default.contents(atPath: path), let found = claude(d, path: path), let pid = found.pid, alive(pid) else { return nil }
        var s = found
        if s.title == nil, let path = s.claudeLogPath { s.title = aiTitle(URL(fileURLWithPath: path)) }
        s.title = s.title.map(AgentLog.redacted)
        return s
    }

    /// Durum dosyası ile başlık ve canlı ekran aynı kayıt yolunu kullanır.
    nonisolated private static func claudeLog(_ state: [String: Any]) -> String? {
        guard let id = state["sessionId"] as? String, !id.isEmpty,
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
              let cwd = state["cwd"] as? String else { return nil }
        let slug = String(cwd.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        return claudeConfig.appendingPathComponent("projects/\(slug)/\(id).jsonl").path
    }

    /// Ad durum dosyasında yoksa konuşma kaydına yazılan son başlık.
    nonisolated private static func aiTitle(_ log: URL) -> String? {
        guard let line = AIUsage.tail(log, bytes: 400_000)?.split(separator: "\n").last(where: { $0.contains("\"ai-title\"") }),
              let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], o["type"] as? String == "ai-title" else { return nil }
        return o["aiTitle"] as? String
    }

    nonisolated static func claude(_ data: Data, path: String) -> Session? {
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pid = j["pid"] as? Int, let state = j["status"] as? String,
              (j["kind"] as? String ?? "interactive") == "interactive" else { return nil }
        let ms = (j["statusUpdatedAt"] as? Double) ?? (j["updatedAt"] as? Double)
        return Session(id: path, tool: .claude, pid: pid_t(pid), folder: AgentLog.redacted(folderName(j["cwd"] as? String)),
                       title: j["nameSource"] as? String == "derived" ? nil : j["name"] as? String,
                       claudeLogPath: claudeLog(j),
                       status: state == "busy" ? .working : (state == "idle" ? .idle : .waiting),
                       since: ms.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date())
    }

    nonisolated private static func readCodex(_ path: String) -> Session? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        do {
            let head = String(decoding: try h.read(upToCount: 256_000) ?? Data(), as: UTF8.self)
            var end = try h.seekToEnd()
            var tasks = CodexTasks()
            var partial = Data()
            var startedInHead = CodexTasks()
            startedInHead.consume(head)
            // Önce en yeni olay bulunur. Büyük araç çıktılarında görev başlangıcı daha geride kalabilir.
            while end > 0, tasks.latest == nil || (!tasks.started && !startedInHead.started) {
                let start = end > 400_000 ? end - 400_000 : 0
                try h.seek(toOffset: start)
                var data = try h.read(upToCount: Int(end - start)) ?? Data()
                data.append(partial)
                if start == 0 {
                    tasks.consume(String(decoding: data, as: UTF8.self))
                } else if let newline = data.firstIndex(of: 10) {
                    tasks.consume(String(decoding: data[data.index(after: newline)...], as: UTF8.self))
                    partial = Data(data[..<newline])
                } else {
                    partial = data
                }
                end = start
                if tasks.latest?.imported == true { return nil }
            }
            tasks.started = tasks.started || startedInHead.started
            return tasks.session(head: head, path: path)
        } catch {
            return nil
        }
    }

    nonisolated static func codex(head: String, tail: String, path: String) -> Session? {
        var tasks = CodexTasks()
        tasks.consume(tail)
        tasks.consume(head)
        return tasks.session(head: head, path: path)
    }

    private struct CodexTasks {
        var latest: (status: Status, stamp: String?, imported: Bool)?
        var started = false

        mutating func consume(_ text: String) {
            for line in text.split(separator: "\n").reversed() where line.contains("task_") || line.contains("turn_aborted") {
                guard let row = AgentLog.object(Data(line.utf8)), row["type"] as? String == "event_msg",
                      let payload = row["payload"] as? [String: Any], let type = payload["type"] as? String,
                      ["task_started", "task_complete", "turn_aborted"].contains(type) else { continue }
                if latest == nil {
                    let imported = (payload["turn_id"] as? String)?.hasPrefix("external-import-turn-") == true
                    latest = (type == "task_started" ? .working : .idle, row["timestamp"] as? String, imported)
                }
                if type == "task_started" { started = true }
                if started || latest?.imported == true { break }
            }
        }

        func session(head: String, path: String) -> Session? {
            guard let latest, !latest.imported, started else { return nil }
            let metadata = head.split(separator: "\n").first.flatMap { AgentLog.object(Data($0.utf8)) }
            let cwd = (metadata?["payload"] as? [String: Any])?["cwd"] as? String
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let since = latest.stamp.flatMap { iso.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) } ?? Date()
            return Session(id: path, tool: .codex, pid: nil, folder: AgentLog.redacted(folderName(cwd)),
                           title: AgentTitles.title(path: path, head: head), status: latest.status, since: since)
        }
    }

    nonisolated private static func folderName(_ cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return "" }
        return cwd == NSHomeDirectory() ? "~" : (cwd as NSString).lastPathComponent
    }

    // MARK: Öne getir

    /// Oturumun çalıştığı terminali (ya da düzenleyiciyi) öne alır: süreç ağacında yukarı çıkıp ilk gerçek uygulamayı bulur.
    func reveal(_ s: Session) {
        if unseen?.id == s.id { unseen = nil }
        var pid = s.pid ?? 0
        while pid > 1 {
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular { app.bringToFront(); return }
            // proc_pidinfo root'un `login` sürecinde izin hatası verir ve zincir Terminal'e varmadan kopar; sysctl her süreci okur.
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.size
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
            guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return }
            pid = info.kp_eproc.e_ppid
        }
    }
}

/// Oturum adı ilk isteğin ilk satırı; değişmediği için bir kez bulunur.
private enum AgentTitles {
    nonisolated(unsafe) private static var found: [String: String] = [:]
    private static let lock = NSLock()

    static func title(path: String, head: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let t = found[path] { return t }
        // İsteğe resim eklendiyse satır ilk 256 KB'a sığmaz.
        var t = AgentLog.title(in: head)
        if t == nil, head.utf8.count >= 250_000, let h = FileHandle(forReadingAtPath: path) {
            t = (try? h.read(upToCount: 12_000_000)).flatMap { AgentLog.title(in: String(decoding: $0, as: UTF8.self)) }
            try? h.close()
        }
        // Henüz istek yazılmadıysa saklama, sonra yeniden bak.
        if let t { found[path] = t }
        return t
    }
}

extension NSRunningApplication {
    /// Arka plandaki Cubby `activate()` ile başka uygulamayı öne çekemiyor (macOS 14+ işbirlikçi etkinleştirme); açma isteği çekebiliyor.
    func bringToFront() {
        guard let url = bundleURL else { activate(); return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}

