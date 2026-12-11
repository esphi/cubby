import AppKit
import CoreGraphics

// MARK: - Yapay zekâ kullanım limitleri (Claude Code + Codex)

/// Kaynaklar (hepsi Mac'te):
/// - Codex: ~/.codex/sessions/**.jsonl içindeki resmi `rate_limits` (yüzde + sıfırlanma).
/// - Claude: `claude -p /usage` (Claude Code'un kendi cevabı; model çağırmaz, limit yemez). Olmazsa ~/.claude/projects kayıtlarından son 5 saat ve 7 günün mesaj/token sayısı + limite takılma bilgisi.
@MainActor
final class AIUsage: ObservableObject {
    struct Window: Equatable {
        var percent: Double?
        var resetsAt: Date?
    }

    struct Claude: Equatable {
        var session = Window()
        var messages5h = 0
        var tokens5h = 0
        var messagesWeek = 0
        var blockedUntil: Date?
        var blockedKind: String?
    }

    /// `/usage` cevabındaki bir satır: "Current week (all models): 8% used · resets Dec 17 at 4am (Europe/Istanbul)".
    struct Limit: Equatable, Identifiable {
        var id: String { name }
        let name: String        // "session", "all models", "Opus"…
        let window: Window
    }

    struct Codex: Equatable {
        var session = Window()
        var week = Window()
        var updated: Date?
    }

    @Published private(set) var claude: Claude?
    @Published private(set) var codex: Codex?
    @Published private(set) var lastRefresh: Date?
    /// Claude'un resmi limitleri; boşsa `claude` bulunamadı ya da giriş yapılmamış, tahmin gösterilir.
    @Published private(set) var claudeLimits: [Limit] = []
    @Published private(set) var claudeAsked: Date?
    private var active = false
    private var lastClaudeRequest: ContinuousClock.Instant?
    private var claudeRequest: Task<Void, Never>?
    private var scanning = false
    private let claudeLogs = ClaudeUsageLogs()
    /// Limit azalınca bir kez haber ver (kalan yüzde).
    var onLow: ((Int) -> Void)?
    private var warned = Set<String>()

    private var timer: Timer?

    func setActive(_ on: Bool) {
        active = on
        timer?.invalidate()
        timer = nil
        guard on else { claudeRequest?.cancel(); return }
        refresh()
        let t = Timer(timeInterval: 90, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        if t.tolerance == 0 { t.tolerance = min(2, t.timeInterval * 0.2) }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        askClaude()
        guard !scanning else { return }
        scanning = true
        let logs = claudeLogs
        let home = FileManager.default.homeDirectoryForCurrentUser
        Task.detached(priority: .utility) {
            let cl = logs.read(in: home.appendingPathComponent(".claude/projects"))
            let cx = AIUsage.readCodex(home: home)
            await MainActor.run {
                self.scanning = false
                if cl != self.claude { self.claude = cl }
                if cx != self.codex { self.codex = cx }
                self.lastRefresh = Date()
            }
        }
    }

    // MARK: Claude: resmi limitler

    private func askClaude() {
        let now = ContinuousClock.now
        guard active, claudeRequest == nil,
              lastClaudeRequest.map({ $0.duration(to: now) >= .seconds(300) }) ?? true else { return }
        lastClaudeRequest = now
        claudeRequest = Task.detached(priority: .utility) {
            let text = await Self.runUsage()
            let limits = text.map { Self.parseLimits($0) } ?? []
            let cancelled = Task.isCancelled
            await MainActor.run {
                self.claudeRequest = nil
                // Panel kapanıp istek yarıda kaldıysa 5 dk bekleme: geri dönünce yeniden sor.
                guard !cancelled, self.active else { if self.claudeAsked == nil || cancelled { self.lastClaudeRequest = nil }; return }
                self.claudeAsked = Date()
                // Geçici hatada eldeki yüzdeyi silme; sıfırlanma anı geçtiyse artık geçersizdir.
                if !limits.isEmpty { self.claudeLimits = limits } else { self.claudeLimits.removeAll { ($0.window.resetsAt ?? .distantPast) < Date() } }
                self.warnIfLow()
            }
        }
    }

    private func warnIfLow() {
        guard let s = claudeLimits.first(where: { $0.name == "session" })?.window, let used = s.percent else { return }
        for step in [95.0, 80.0] where used >= step {
            let key = "\(Int(step))-\(Int((s.resetsAt?.timeIntervalSince1970 ?? 0) / 600))"
            if warned.insert(key).inserted { warned.insert("80-" + key.split(separator: "-")[1]); onLow?(max(0, 100 - Int(used))) }
            return
        }
    }

    nonisolated static let claudePath: String? = {
        let home = NSHomeDirectory()
        return ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(home)/.claude/local/claude", "\(home)/.npm-global/bin/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    /// Kullanıcının hook'ları, MCP sunucuları ve oturum geçmişi devreye girmez.
    nonisolated private static let usageQueue = DispatchQueue(label: "Cubby.claude-limit", qos: .utility)

    nonisolated private static func runUsage() async -> String? {
        guard !Task.isCancelled, let path = claudePath else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = ["-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--settings", #"{"disableAllHooks":true}"#]
        p.currentDirectoryURL = FileManager.default.temporaryDirectory
        var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("CLAUDE") }
        env["PATH"] = "\((path as NSString).deletingLastPathComponent):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        p.environment = env
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        return await TimedProcess.run(p, on: usageQueue, timeout: 30) { String(decoding: $0, as: UTF8.self) }
    }

    nonisolated static func parseLimits(_ text: String, now: Date = Date()) -> [Limit] {
        text.split(separator: "\n").compactMap { raw in
            let line = String(raw)
            guard let m = line.wholeMatch(of: #/\s*Current (session|week)(?: \((.+?)\))?: (\d+)% used(?: · resets (.+?)(?: \((.+?)\))?)?\s*/#) else { return nil }
            let tz = m.5.flatMap { TimeZone(identifier: String($0)) } ?? .current
            return Limit(name: m.1 == "session" ? "session" : String(m.2 ?? "all models"),
                         window: Window(percent: Double(m.3), resetsAt: m.4.flatMap { resetDate(String($0), tz, now) }))
        }
    }

    /// "Dec 10 at 9:50pm", "Dec 17 at 4am", "9:50pm".
    nonisolated private static func resetDate(_ s: String, _ tz: TimeZone, _ now: Date) -> Date? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        for (format, dated) in [("MMM d 'at' h:mma", true), ("MMM d 'at' ha", true), ("h:mma", false), ("ha", false)] {
            f.dateFormat = format
            guard let t = f.date(from: s.replacingOccurrences(of: ",", with: "")) else { continue }
            var c = cal.dateComponents([.month, .day, .hour, .minute], from: t)
            c.year = cal.component(.year, from: now)
            if !dated { c.month = cal.component(.month, from: now); c.day = cal.component(.day, from: now) }
            guard let d = cal.date(from: c) else { return nil }
            // Yıl (ya da gün) yazmıyor: geçmişte kaldıysa sonrakidir.
            return d > now.addingTimeInterval(-86400 / (dated ? 1 : 1440)) ? d : cal.date(byAdding: dated ? .year : .day, value: 1, to: d)
        }
        return nil
    }

    // MARK: Codex

    nonisolated static func readCodex(home: URL) -> Codex? {
        let root = home.appendingPathComponent(".codex/sessions")
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return nil }
        var files: [(URL, Date)] = []
        for case let u as URL in en where u.pathExtension == "jsonl" {
            files.append((u, (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast))
        }
        // Yeni açılan, içe aktarılan ya da `codex exec` ile devredilen oturumda limit satırı boş (null) olur; bulunana kadar öncekilere bak.
        for (file, date) in files.sorted(by: { $0.1 > $1.1 }).prefix(200) {
            guard let text = tail(file, bytes: 400_000) else { continue }
            for line in text.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
                guard let d = line.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) else { continue }
                guard let rl = findKey("rate_limits", in: obj) as? [String: Any] else { continue }
                func win(_ k: String) -> Window {
                    let w = rl[k] as? [String: Any]
                    return Window(percent: (w?["used_percent"] as? NSNumber)?.doubleValue,
                                  resetsAt: (w?["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
                }
                var cx = Codex(session: win("primary"), week: win("secondary"), updated: date)
                // Sıfırlanma geçtiyse yüzde artık geçersiz: sıfır say.
                if let r = cx.session.resetsAt, r < Date() { cx.session.percent = 0 }
                if let r = cx.week.resetsAt, r < Date() { cx.week.percent = 0 }
                return cx
            }
        }
        return nil
    }

    nonisolated private static func findKey(_ key: String, in obj: Any) -> Any? {
        if let d = obj as? [String: Any] {
            if let v = d[key] { return v }
            for v in d.values { if let f = findKey(key, in: v) { return f } }
        } else if let a = obj as? [Any] {
            for v in a { if let f = findKey(key, in: v) { return f } }
        }
        return nil
    }

    /// Dosyanın son `bytes` kadarını okur (büyük kayıt dosyaları için).
    nonisolated static func tail(_ url: URL, bytes: Int) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        let start = size > UInt64(bytes) ? size - UInt64(bytes) : 0
        try? h.seek(toOffset: start)
        guard let d = try? h.readToEnd() else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
}

// MARK: - Ekran süresi (uygulama başına, Mac'te kalır)

@MainActor
final class ScreenTime: ObservableObject {
    struct Day: Codable, Equatable {
        var seconds: [String: Double] = [:]      // bundleID → saniye
    }

    @Published private(set) var days: [String: Day] = [:]   // "yyyy-MM-dd" → gün
    @Published private(set) var names: [String: String] = [:]

    private var current: (id: String, since: Date)?
    private var timer: Timer?
    private let fileURL: URL
    private var dirty = false
    /// Bu süreden uzun dokunulmazsa sayım durur.
    private let idleLimit: Double = 120

    init() {
        let dir = Migration.dataDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("ekran-suresi.json")
        if let d = try? Data(contentsOf: fileURL),
           let j = try? JSONDecoder().decode(Stored.self, from: d) {
            days = j.days
            names = j.names
        }
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.switchTo(app) }
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.flush(stop: true) }
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.switchTo(NSWorkspace.shared.frontmostApplication) }
            }
        }
        switchTo(NSWorkspace.shared.frontmostApplication)
        // Dakikada bir: boşta mı bak, kaydı yaz.
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        if t.tolerance == 0 { t.tolerance = min(2, t.timeInterval * 0.2) }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private struct Stored: Codable { var days: [String: Day]; var names: [String: String] }

    private static func key(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Son klavye/fare hareketinden bu yana geçen süre.
    private var idleSeconds: Double {
        let types: [CGEventType] = [.mouseMoved, .keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .leftMouseDragged]
        return types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }

    private func switchTo(_ app: NSRunningApplication?) {
        flush(stop: false)
        guard let app, let id = app.bundleIdentifier, id != "com.apple.loginwindow" else { current = nil; return }
        if let n = app.localizedName { names[id] = n }
        current = (id, Date())
    }

    /// Süren parçayı bugüne ekle.
    private func flush(stop: Bool) {
        if let c = current {
            var end = Date()
            // Boştaysa son dokunuşa kadar say.
            let idle = idleSeconds
            if idle > idleLimit { end = end.addingTimeInterval(-idle) }
            let secs = end.timeIntervalSince(c.since)
            if secs > 0 { add(c.id, secs, at: c.since) }
            current = stop ? nil : (c.id, Date())
            dirty = true
        }
    }

    private func add(_ id: String, _ secs: Double, at start: Date) {
        let cal = Calendar.current
        for (day, seconds) in ScreenTimeDays.split(from: start, to: start.addingTimeInterval(secs), calendar: cal) {
            days[Self.key(day), default: Day()].seconds[id, default: 0] += seconds
        }
    }

    private func tick() {
        if idleSeconds > idleLimit {
            flush(stop: true)
        } else if current == nil {
            switchTo(NSWorkspace.shared.frontmostApplication)
        } else {
            flush(stop: false)
        }
        save()
    }

    /// Uygulama kapanırken süren parçayı kaydet.
    func finish() {
        flush(stop: true)
        save()
    }

    func save() {
        guard dirty else { return }
        dirty = false
        // 35 günden eskisini at.
        let cutoff = Self.key(Calendar.current.date(byAdding: .day, value: -35, to: Date()) ?? Date())
        days = days.filter { $0.key >= cutoff }
        if let d = try? JSONEncoder().encode(Stored(days: days, names: names)) { try? d.write(to: fileURL, options: .atomic) }
    }

    // MARK: Görünüm için

    /// Bugün (süren parça dahil).
    func today() -> [(id: String, seconds: Double)] {
        var d = days[Self.key(Date())]?.seconds ?? [:]
        if let c = current, idleSeconds < idleLimit {
            d[c.id, default: 0] += Date().timeIntervalSince(max(c.since, Calendar.current.startOfDay(for: Date())))
        }
        return d.map { ($0.key, $0.value) }.sorted { $0.seconds > $1.seconds }
    }

    func total(daysAgo: Int) -> Double {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!
        if daysAgo == 0 { return today().reduce(0) { $0 + $1.seconds } }
        return days[Self.key(date)]?.seconds.values.reduce(0, +) ?? 0
    }

    func name(_ id: String) -> String {
        names[id] ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent ?? id
    }

    func icon(_ id: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    static func duration(_ s: Double) -> String {
        let m = Int(s / 60)
        if m < 1 { return L("<1 dk") }
        return m >= 60 ? L("%ld sa %ld dk", m / 60, m % 60) : L("%ld dk", m)
    }
}
