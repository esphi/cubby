import AppKit
import EventKit
import UserNotifications

struct CaptureDestination: Identifiable, Equatable {
    let id: String
    let account: String
    let title: String
    let writable: Bool

    var label: String { account.isEmpty ? title : "\(account) · \(title)" }

    static func resolve(selected: String, systemDefault: String?, in destinations: [Self]) -> String? {
        for id in [selected, systemDefault].compactMap({ $0 }) {
            if destinations.contains(where: { $0.id == id && $0.writable }) { return id }
        }
        return nil
    }
}

enum CaptureError: Error { case unavailable, notes, undo }

struct CaptureUndo {
    private(set) var id: UUID?
    private var expires: Date?
    private var action: (() throws -> Void)?

    mutating func record(now: Date = .now, action: @escaping () throws -> Void) -> UUID {
        let id = UUID()
        self.id = id
        self.expires = now.addingTimeInterval(6)
        self.action = action
        return id
    }

    mutating func clear(_ id: UUID) {
        guard self.id == id else { return }
        self.id = nil
        expires = nil
        action = nil
    }

    @discardableResult
    mutating func undo(_ id: UUID, now: Date = .now) throws -> Bool {
        guard self.id == id, let expires, now < expires, let action else { return false }
        try action()
        clear(id)
        return true
    }
}

extension Agenda {
    func captureDestinations(_ entity: EKEntityType) -> [CaptureDestination] {
        guard entity == .event ? calendarAllowed : remindersAllowed else { return [] }
        return store.calendars(for: entity).map {
            CaptureDestination(id: $0.calendarIdentifier, account: $0.source.title,
                               title: $0.title, writable: $0.allowsContentModifications)
        }
    }

    var captureHasGoogle: Bool {
        calendarAllowed && store.calendars(for: .event).contains {
            let name = $0.source.title.lowercased()
            return name.contains("google") || name.contains("gmail")
        }
    }

    func saveCapture(_ draft: CaptureDraft, selected: String) throws -> () throws -> Void {
        let entity: EKEntityType = draft.kind == .event ? .event : .reminder
        let systemDefault = entity == .event ? store.defaultCalendarForNewEvents : store.defaultCalendarForNewReminders()
        guard let id = CaptureDestination.resolve(selected: selected, systemDefault: systemDefault?.calendarIdentifier,
                                                  in: captureDestinations(entity)),
              let destination = store.calendar(withIdentifier: id) else { throw CaptureError.unavailable }
        let calendar = Calendar.current
        let recurrence: EKRecurrenceRule? = (draft.kind == .annual ? CaptureRepeat.yearly : draft.recurrence).map {
            let frequency: EKRecurrenceFrequency
            switch $0 {
            case .daily: frequency = .daily
            case .weekly: frequency = .weekly
            case .monthly: frequency = .monthly
            case .yearly: frequency = .yearly
            }
            return EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil)
        }
        let item: EKCalendarItem
        if entity == .event {
            guard let date = draft.date else { throw CaptureError.unavailable }
            let event = EKEvent(eventStore: store)
            event.startDate = draft.hasTime ? date : calendar.startOfDay(for: date)
            event.endDate = draft.hasTime ? date.addingTimeInterval(draft.duration ?? 3600)
                : calendar.date(byAdding: .day, value: 1, to: event.startDate)
            event.isAllDay = !draft.hasTime
            event.location = draft.location
            item = event
        } else {
            let reminder = EKReminder(eventStore: store)
            if let date = draft.date {
                var civil = Calendar(identifier: .gregorian)
                civil.timeZone = calendar.timeZone
                let fields: Set<Calendar.Component> = draft.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
                var components = civil.dateComponents(fields, from: date)
                components.calendar = civil
                if draft.hasTime { components.timeZone = civil.timeZone }
                reminder.dueDateComponents = components
                if recurrence != nil { reminder.startDateComponents = components }
                if draft.hasTime { reminder.addAlarm(EKAlarm(absoluteDate: date)) }
            }
            item = reminder
        }
        item.title = draft.title
        item.calendar = destination
        item.notes = draft.person.map { L("Kişi: %@", $0) }
        if let recurrence { item.addRecurrenceRule(recurrence) }
        if let event = item as? EKEvent {
            try store.save(event, span: .futureEvents, commit: true)
        } else if let reminder = item as? EKReminder {
            try store.save(reminder, commit: true)
        }
        // Geri alma yalnız bu kaydetmenin EventKit nesnesini kullanır.
        reload()
        return { [weak self] in
            guard let self else { throw CaptureError.undo }
            if let event = item as? EKEvent {
                try store.remove(event, span: .futureEvents, commit: true)
            } else if let reminder = item as? EKReminder {
                try store.remove(reminder, commit: true)
            }
            reload()
        }
    }
}

@MainActor
enum CaptureNotes {
    static func save(_ title: String) throws -> () throws -> Void {
        let html = title.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>")
        let script = """
        tell application id "com.apple.Notes"
            tell default account
                set createdNote to make new note at default folder with properties {body:\(literal("<div>" + html + "</div>"))}
                return id of createdNote
            end tell
        end tell
        """
        guard let id = try run(script).stringValue, !id.isEmpty else { throw CaptureError.notes }
        return {
            _ = try run("""
                tell application id "com.apple.Notes"
                    delete note id \(literal(id))
                end tell
                """)
        }
    }

    private static func literal(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func run(_ script: String) throws -> NSAppleEventDescriptor {
        var error: NSDictionary?
        guard let result = NSAppleScript(source: script)?.executeAndReturnError(&error), error == nil else {
            throw CaptureError.notes
        }
        return result
    }
}

@MainActor
final class CaptureTimers: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private nonisolated static let notificationCategory = "cubby.capture.timer"
    struct Entry: Identifiable {
        let id: UUID
        let title: String
        let end: Date
    }

    @Published private var entries: [Entry] = []
    @Published private(set) var completion: String?
    private var clearCompletion: Task<Void, Never>?
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var wakeObserver: NSObjectProtocol?
    var onFinish: ((String) -> Void)?
    var next: Entry? { entries.first }

    override init() {
        super.init()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishDue() }
        }
    }

    deinit {
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        for task in tasks.values { task.cancel() }
        clearCompletion?.cancel()
    }

    func start(title: String, end: Date) -> () throws -> Void {
        let id = UUID()
        entries.append(Entry(id: id, title: title, end: end))
        entries.sort { $0.end < $1.end }
        if Bundle.main.bundleIdentifier != nil {
            let center = UNUserNotificationCenter.current()
            center.delegate = self
            center.requestAuthorization(options: [.alert]) { _, _ in }
        }
        tasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            self?.finish(id)
        }
        return { [weak self] in self?.remove(id) }
    }

    private func finishDue() {
        for entry in entries where entry.end <= .now { finish(entry.id) }
    }

    private func remove(_ id: UUID) {
        tasks.removeValue(forKey: id)?.cancel()
        entries.removeAll { $0.id == id }
    }

    private func finish(_ id: UUID) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        remove(id)
        let title = L("Sayaç bitti")
        NSSound.beep()
        let notice = L("%@ · %@", title, entry.title)
        completion = notice
        onFinish?(notice)
        clearCompletion?.cancel()
        clearCompletion = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { self?.completion = nil }
        }
        if Bundle.main.bundleIdentifier != nil {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = entry.title
            content.categoryIdentifier = Self.notificationCategory
            UNUserNotificationCenter.current().add(.init(identifier: id.uuidString, content: content, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.content.categoryIdentifier == Self.notificationCategory ? [.banner, .list] : []
    }
}
