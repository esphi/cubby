import AppKit
import UserNotifications

/// Odak sayacı (pomodoro). Kapalı notch'ta kalan süre görünür.
@MainActor
final class Focus: ObservableObject {
    enum Phase: String { case work = "Odak", rest = "Mola" }

    @Published private(set) var phase: Phase = .work
    @Published private(set) var running = false
    @Published private(set) var paused = false
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var total: TimeInterval = 0
    @Published private(set) var completedToday = 0
    @Published private(set) var todo: Agenda.Todo?
    @Published private(set) var finishedTodo: Agenda.Todo?
    @Published var lastWorkMinutes = 25

    private var endDate: Date?
    private var timer: Timer?

    init() {
        let d = UserDefaults.standard
        refreshDay()
        lastWorkMinutes = max(5, d.integer(forKey: "odakDk") == 0 ? 25 : d.integer(forKey: "odakDk"))
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDay() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDay() }
        }
    }

    var progress: Double { total > 0 ? 1 - remaining / total : 0 }

    var remainingText: String {
        let s = Int(remaining.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    func start(minutes: Int, phase: Phase = .work, todo: Agenda.Todo? = nil) {
        self.todo = todo
        finishedTodo = nil
        requestNotifications()
        self.phase = phase
        if phase == .work {
            lastWorkMinutes = minutes
            UserDefaults.standard.set(minutes, forKey: "odakDk")
        }
        total = TimeInterval(minutes * 60)
        remaining = total
        endDate = Date().addingTimeInterval(total)
        running = true
        paused = false
        startTimer()
    }

    func togglePause() {
        guard running else { return }
        if paused {
            endDate = Date().addingTimeInterval(remaining)
            paused = false
            startTimer()
        } else {
            guard let end = endDate else { return }
            remaining = max(0, end.timeIntervalSinceNow)
            if remaining == 0 { finish(at: end); return }
            paused = true
            timer?.invalidate()
        }
    }

    func stop() {
        todo = nil
        finishedTodo = nil
        running = false
        paused = false
        timer?.invalidate()
        timer = nil
        remaining = 0
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick() {
        guard running, !paused, let end = endDate else { return }
        remaining = max(0, end.timeIntervalSinceNow)
        if remaining <= 0 { finish(at: end) }
    }

    private func finish(at end: Date) {
        let was = phase
        let task = todo
        stop()
        if was == .work {
            let defaults = UserDefaults.standard
            let day = Self.dayKey(end)
            let count = (defaults.string(forKey: "odakGun") == day ? defaults.integer(forKey: "odakSayi") : 0) + 1
            defaults.set(day, forKey: "odakGun")
            defaults.set(count, forKey: "odakSayi")
            refreshDay()
            if let task {
                finishedTodo = task
                notify(L("Odak bitti"), task.title)
                return
            }
            notify(L("Odak bitti"), L("Güzel iş. 5 dakika mola ver, gözlerini uzağa dinlendir."))
            start(minutes: count % 4 == 0 ? 15 : 5, phase: .rest)
        } else {
            notify(L("Mola bitti"), L("Hazırsan yeni odak turunu başlat."))
        }
    }

    private func refreshDay() {
        let defaults = UserDefaults.standard
        let count = defaults.string(forKey: "odakGun") == Self.dayKey(Date()) ? defaults.integer(forKey: "odakSayi") : 0
        if completedToday != count { completedToday = count }
    }

    private static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// Paket dışı çalışırken (geliştirme önizlemesi) bildirim merkezi çöker.
    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil }

    private func requestNotifications() {
        guard canNotify else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notify(_ title: String, _ body: String) {
        guard canNotify else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }
}
