import AppKit
import EventKit

/// Apple Takvim + Anımsatıcılar. İzin, kullanıcı "Bağla"ya basınca istenir.
@MainActor
final class Agenda: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let color: NSColor
        var joinURL: URL?
    }

    struct Todo: Identifiable, Equatable {
        let id: String
        let title: String
        let timing: ReminderTiming

        var dismissalKey: String? {
            timing.annualYear.map { "gizliYillikAnimsatici.\($0).\(id)" }
        }
    }

    @Published private(set) var events: [Item] = []
    @Published private var reminderRows: [Todo] = []
    @Published private(set) var calendarAllowed = false
    @Published private(set) var remindersAllowed = false

    var onLastTodayDone: (() -> Void)?

    let store = EKEventStore()
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var wakeObserver: NSObjectProtocol?
    private var reminderReload = 0

    var todos: [Todo] { reminderRows.filter { $0.timing.status != .old } }
    var oldTodos: [Todo] { reminderRows.filter { $0.timing.status == .old } }
    var homeTodos: [Todo] {
        let active = todos
        let dated = active.filter { $0.timing.date != nil }
        return dated.isEmpty ? active : dated
    }
    var hasBirthdayToday: Bool {
        reminderRows.contains {
            $0.timing.occasion == .birthday && $0.timing.status == .today()
        }
    }

    init() {
        calendarAllowed = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        remindersAllowed = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        observers.append(NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.objectWillChange.send()
                self?.reload()
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let calendar = EKEventStore.authorizationStatus(for: .event) == .fullAccess
                let reminders = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
                guard calendar != self.calendarAllowed || reminders != self.remindersAllowed else { return }
                self.calendarAllowed = calendar
                self.remindersAllowed = reminders
                self.reload()
            }
        })
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        reload()
    }

    deinit {
        timer?.invalidate()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }

    func connectCalendar() {
        Task {
            let ok = (try? await store.requestFullAccessToEvents()) ?? false
            calendarAllowed = ok
            reload()
        }
    }

    func connectReminders() {
        Task {
            let ok = (try? await store.requestFullAccessToReminders()) ?? false
            remindersAllowed = ok
            reload()
        }
    }

    func reload() {
        let cal = Calendar.current
        let now = Date()
        if calendarAllowed {
            let end = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: now))!
            let pred = store.predicateForEvents(withStart: cal.startOfDay(for: now), end: end, calendars: nil)
            let list = store.events(matching: pred)
                .filter { $0.endDate > now }
                .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
                .prefix(12)
                .map { e in
                    Item(id: e.eventIdentifier ?? UUID().uuidString, title: e.title ?? "Etkinlik", start: e.startDate,
                         end: e.endDate, allDay: e.isAllDay, color: e.calendar.map { NSColor(cgColor: $0.cgColor) ?? .systemBlue } ?? .systemBlue,
                         joinURL: Agenda.meetingLink(e))
                }
            let arr = Array(list)
            if arr != events { events = arr }
        } else if !events.isEmpty {
            events = []
        }
        reminderReload += 1
        if remindersAllowed {
            let request = reminderReload
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = cal.timeZone
            let reminderCalendar = gregorian
            let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
            store.fetchReminders(matching: pred) { [weak self] rems in
                let items: [Todo] = (rems ?? []).compactMap { r in
                    let components = r.dueDateComponents
                    let hasTime = components?.hour != nil || components?.minute != nil || components?.second != nil
                    let due = components.flatMap {
                        var civilDate = $0
                        if !hasTime { civilDate.timeZone = reminderCalendar.timeZone }
                        return reminderCalendar.date(from: civilDate)
                    }
                    let title = r.title ?? ""
                    let repeatsYearly = r.recurrenceRules?.contains { $0.frequency == .yearly } ?? false
                    let timing = ReminderTiming.evaluate(due: due, hasTime: hasTime, title: title,
                                                         repeatsYearly: repeatsYearly, now: now, timeZone: reminderCalendar.timeZone)
                    guard timing.status != .hidden else { return nil }
                    return Todo(id: r.calendarItemIdentifier, title: title, timing: timing)
                }
                .sorted {
                    if $0.timing.status.order == $1.timing.status.order, $0.timing.date == $1.timing.date {
                        return $0.id < $1.id
                    }
                    return $0.timing.precedes($1.timing)
                }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.reminderReload == request else { return }
                        let visible = items.filter { todo in
                            guard let key = todo.dismissalKey else { return true }
                            return !UserDefaults.standard.bool(forKey: key)
                        }
                        if self.reminderRows != visible { self.reminderRows = visible }
                        self.scheduleNextTransition()
                    }
                }
            }
        } else if !reminderRows.isEmpty {
            reminderRows = []
        }
        scheduleNextTransition()
    }

    private func scheduleNextTransition() {
        // Yalnız yaklaşan toplantı ve süresi dolan öğeler için yeniden yükle.
        timer?.invalidate()
        timer = nil
        let meetings = events.flatMap { [$0.start.addingTimeInterval(-10 * 60), $0.end] }
        let deadlines = reminderRows.compactMap { todo -> Date? in
            guard case .today(hour: .some, minute: _) = todo.timing.status else { return nil }
            return todo.timing.date?.addingTimeInterval(0.1)
        }
        let now = Date()
        guard let next = (meetings + deadlines).filter({ $0 > now }).min() else { return }
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.objectWillChange.send()
                self?.reload()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func complete(_ todo: Todo) {
        if let key = todo.dismissalKey {
            UserDefaults.standard.set(true, forKey: key)
            reminderRows.removeAll { $0.id == todo.id }
            return
        }
        guard let r = store.calendarItem(withIdentifier: todo.id) as? EKReminder else { return }
        r.isCompleted = true
        do { try store.save(r, commit: true) } catch { return }
        let today = Calendar.current
        let completedToday = reminderRows.contains {
            $0.id == todo.id && $0.timing.date.map(today.isDateInToday) == true
        }
        reminderRows.removeAll { $0.id == todo.id }
        if completedToday, !reminderRows.contains(where: { $0.dismissalKey == nil && $0.timing.date.map(today.isDateInToday) == true }) {
            onLastTodayDone?()
        }
        reload()
    }

    @discardableResult
    func addTodo(_ title: String, due: DateComponents? = nil) -> Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, remindersAllowed, let cal = store.defaultCalendarForNewReminders() else { return false }
        let r = EKReminder(eventStore: store)
        r.title = t
        r.calendar = cal
        if let due {
            r.dueDateComponents = due
            // Saat belliyse o anda uyarsın.
            if due.hour != nil, let at = Calendar.current.date(from: due) { r.addAlarm(EKAlarm(absoluteDate: at)) }
        }
        do { try store.save(r, commit: true) } catch { return false }
        reload()
        return true
    }

    /// 10 dakika içinde başlayacak ya da şu an süren (tüm gün olmayan) etkinlik.
    var upcoming: Item? {
        let now = Date()
        return events.first { !$0.allDay && $0.start.timeIntervalSince(now) <= 10 * 60 && $0.end > now }
    }

    /// Etkinliğin bağlantısında, konumunda ya da notunda geçen toplantı linki.
    static func meetingLink(_ e: EKEvent) -> URL? {
        let pattern = #"https://(meet\.google\.com|[\w.-]*zoom\.us|teams\.microsoft\.com|teams\.live\.com|[\w.-]*webex\.com|facetime\.apple\.com|whereby\.com|discord\.gg)/[^\s<>"')\]]*"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        for text in [e.url?.absoluteString, e.location, e.notes].compactMap({ $0 }) {
            let ns = text as NSString
            if let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                return URL(string: ns.substring(with: m.range))
            }
        }
        return nil
    }

    func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}
