import EventKit
import SwiftUI

@MainActor
final class CaptureEditor: ObservableObject {
    @Published var text = "" {
        didSet { if oldValue != text { revise() } }
    }
    @Published private(set) var draft: CaptureDraft?
    @Published private(set) var refining = false
    @Published private(set) var message: String?
    @Published private(set) var undoID: UUID?
    private var refinement: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var undo = CaptureUndo()
    private var lastFocusRequest = 0

    func takeFocusRequest(_ request: Int) -> Bool {
        guard request != lastFocusRequest else { return false }
        lastFocusRequest = request
        return true
    }

    private func revise() {
        refinement?.cancel()
        message = nil
        refining = false
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            draft = nil
            return
        }
        let original = text
        let rules = CaptureRules.parse(original)
        draft = formatted(rules)
        guard !rules.confident, LocalAI.support == .ready else { return }
        refining = true
        refinement = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let result = await LocalAI.capture(original)
            guard !Task.isCancelled, let self else { return }
            if let result { draft = formatted(result) }
            refining = false
        }
    }

    private func formatted(_ input: CaptureDraft) -> CaptureDraft {
        var draft = input
        if draft.title.isEmpty, draft.kind != .note { draft.title = draft.kind.label }
        if draft.kind == .alarm, let date = draft.date, !draft.hasTime {
            draft.date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date)
            if let date = draft.date, date <= .now {
                draft.date = Calendar.current.date(byAdding: .day, value: 1, to: date)
            }
            draft.hasTime = true
        }
        return draft
    }

    func changeKind(_ kind: CaptureKind) {
        guard var draft else { return }
        stopRefining()
        draft.kind = kind
        if kind != .event { draft.duration = nil }
        if kind == .annual { draft.recurrence = .yearly }
        draft = formatted(draft)
        self.draft = draft
    }

    func changeDate(_ date: Date) {
        guard var draft else { return }
        stopRefining()
        draft.date = date
        draft.hasTime = true
        if draft.kind == .timer { draft.duration = nil }
        self.draft = draft
    }

    func changeEnd(_ end: Date) {
        guard var draft, let start = draft.date, end > start else { return }
        stopRefining()
        draft.duration = end.timeIntervalSince(start)
        self.draft = draft
    }

    func stopRefining() {
        refinement?.cancel()
        refining = false
    }

    func save(_ action: (CaptureDraft) throws -> (() throws -> Void)) {
        guard let draft, draft.canSave, !refining else { return }
        do {
            let reversal = try action(draft)
            let id = undo.record(action: reversal)
            undoID = id
            text = ""
            message = L("Eklendi")
            expiry?.cancel()
            expiry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled, let self else { return }
                undo.clear(id)
                if undoID == id {
                    undoID = nil
                    if message == L("Eklendi") { message = nil }
                }
            }
        } catch {
            message = draft.kind == .note ? L("Not eklenemedi. Sistem Ayarları’nda Notlar otomasyon iznini kontrol et.")
                : L("Eklenemedi. Hedefi ve saati kontrol et.")
        }
    }

    func undoLast() {
        guard let id = undoID else { return }
        do {
            if try undo.undo(id) { message = L("Geri alındı") }
            undoID = nil
        } catch {
            message = L("Geri alınamadı")
        }
    }
}

extension CaptureKind {
    var label: String {
        switch self {
        case .reminder: L("Anımsatıcı")
        case .event: L("Takvim")
        case .timer: L("Sayaç")
        case .alarm: L("Saatli anımsatıcı")
        case .annual: L("Yıllık anımsatıcı")
        case .note: L("Notlar")
        }
    }

    var icon: String {
        switch self {
        case .reminder: "checklist"
        case .event: "calendar"
        case .timer: "timer"
        case .alarm: "alarm"
        case .annual: "repeat"
        case .note: "note.text"
        }
    }

    var entity: EKEntityType? {
        switch self {
        case .reminder, .alarm, .annual: .reminder
        case .event: .event
        case .timer, .note: nil
        }
    }
}

struct CaptureView: View {
    @ObservedObject var c: NotchController
    @ObservedObject var editor: CaptureEditor
    @ObservedObject var agenda: Agenda
    @FocusState private var focused: Bool
    @State private var editingDate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: "plus").foregroundStyle(Tone.accent).accessibilityHidden(true)
                TextField(L("Cubby’ye söyle"), text: $editor.text)
                    .textFieldStyle(.plain).focused($focused).onSubmit(submit)
                if editor.refining { ProgressView().controlSize(.small).accessibilityLabel(L("Cümle çözümleniyor")) }
                if let message = editor.message {
                    Text(message).foregroundStyle(.secondary).lineLimit(1).help(message)
                }
                if editor.undoID != nil {
                    Button(L("Geri al")) { editor.undoLast() }.buttonStyle(CubbyButton())
                }
            }
            if let draft = editor.draft {
                preview(draft)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        .onChange(of: c.captureRequest, initial: true) { _, request in
            if editor.takeFocusRequest(request) { focused = true }
        }
    }

    private func preview(_ draft: CaptureDraft) -> some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(CaptureKind.allCases, id: \.self) { kind in
                    Button { editor.changeKind(kind) } label: { Label(kind.label, systemImage: kind.icon) }
                }
            } label: {
                Label(draft.kind.label, systemImage: draft.kind.icon)
            }
            .fixedSize()

            if draft.kind != .note {
                Text("·").accessibilityHidden(true)
                Button(dateLabel(draft)) { editingDate.toggle() }
                    .buttonStyle(.plain).foregroundStyle(Tone.accent).fixedSize()
                    .accessibilityHint(L("Tarihi veya saati değiştir"))
                    .popover(isPresented: $editingDate) {
                        dateEditor(draft).padding(12)
                    }
            }
            Text("·").accessibilityHidden(true)
            Text(draft.title).lineLimit(1).layoutPriority(1).help(draft.title)
            let repeatLabel = draft.kind == .annual ? nil : draft.recurrence?.label
            let details = [draft.location, draft.person, repeatLabel].compactMap { $0 }.joined(separator: " · ")
            if !details.isEmpty {
                Text("· " + details).foregroundStyle(.secondary).lineLimit(1).help(details)
            }
            Spacer(minLength: 4)
            if let entity = draft.kind.entity, !allowed(entity) {
                Button(entity == .event ? L("Takvime izin ver") : L("Anımsatıcılara izin ver")) {
                    let status = EKEventStore.authorizationStatus(for: entity)
                    if status == .denied || status == .restricted {
                        openCaptureSettings(entity == .event ? "Privacy_Calendars" : "Privacy_Reminders")
                    } else if entity == .event {
                        agenda.connectCalendar()
                    } else {
                        agenda.connectReminders()
                    }
                }
                .buttonStyle(CubbyButton())
            } else {
                Button(L("Ekle"), action: submit)
                    .buttonStyle(CubbyButton())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.canSave || editor.refining)
            }
        }
    }

    private func dateEditor(_ draft: CaptureDraft) -> some View {
        let suggested = draft.date ?? Date().addingTimeInterval(3600)
        return VStack(alignment: .leading, spacing: 8) {
            DatePicker(L("Tarih ve saat"), selection: Binding(get: { suggested }, set: editor.changeDate),
                       displayedComponents: [.date, .hourAndMinute])
            if draft.kind == .event, let date = draft.date, draft.hasTime {
                DatePicker(L("Bitiş"), selection: Binding(get: { date.addingTimeInterval(draft.duration ?? 3600) },
                                                          set: editor.changeEnd),
                           in: date.addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
            }
            if draft.date == nil || !draft.hasTime {
                Button(L("Bu saati kullan")) { editor.changeDate(suggested); editingDate = false }
            }
        }
        .environment(\.locale, Locale(identifier: Lang.isEnglish ? "en_US" : "tr_TR"))
    }

    private func dateLabel(_ draft: CaptureDraft) -> String {
        guard let date = draft.date else { return draft.needsDate ? L("Saat seç") : L("Tarih yok") }
        let locale = Locale(identifier: Lang.isEnglish ? "en_US" : "tr_TR")
        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
        guard draft.hasTime else { return day }
        let format = DateFormatter()
        format.locale = locale
        format.dateFormat = Lang.isEnglish ? "HH:mm" : "HH.mm"
        let start = format.string(from: date)
        if draft.kind == .timer, let duration = draft.duration {
            let style = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes, .seconds], width: .abbreviated)
                .locale(locale)
            return Duration.seconds(duration).formatted(style)
        }
        if draft.kind == .event {
            let end = date.addingTimeInterval(draft.duration ?? 3600)
            if !Calendar.current.isDate(end, inSameDayAs: date) {
                let endDay = end.formatted(.dateTime.day().month(.abbreviated).locale(locale))
                return "\(day) \(start)–\(endDay) \(format.string(from: end))"
            }
            return "\(day) \(start)–\(format.string(from: end))"
        }
        return "\(day) \(start)"
    }

    private func allowed(_ entity: EKEntityType) -> Bool { entity == .event ? agenda.calendarAllowed : agenda.remindersAllowed }

    private func submit() {
        guard let draft = editor.draft, draft.kind.entity.map(allowed) ?? true else { return }
        editor.save { draft in
            switch draft.kind {
            case .timer:
                let end = draft.duration.map { Date().addingTimeInterval($0) } ?? draft.date
                guard let end, end > .now else { throw CaptureError.unavailable }
                return c.captureTimers.start(title: draft.title, end: end)
            case .note:
                return try CaptureNotes.save(draft.title)
            default:
                let settings = c.store.settings
                return try agenda.saveCapture(draft, selected: draft.kind == .event ? settings.yakalamaTakvimi : settings.yakalamaAnimsaticiListesi)
            }
        }
    }
}

private extension CaptureRepeat {
    var label: String {
        switch self {
        case .daily: L("Her gün")
        case .weekly: L("Her hafta")
        case .monthly: L("Her ay")
        case .yearly: L("Her yıl")
        }
    }
}

@MainActor
func openCaptureSettings(_ pane: String) {
    if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)") {
        NSWorkspace.shared.open(url)
    }
}

struct CaptureTimerReadout: View {
    let entry: CaptureTimers.Entry

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(ceil(entry.end.timeIntervalSince(context.date))))
            let time = seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
                : String(format: "%d:%02d", seconds / 60, seconds % 60)
            Label(time, systemImage: "timer")
                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: "#FFB86B")).help(entry.title)
                .accessibilityLabel(L("%@ · %@", entry.title, time))
        }
    }
}

struct CaptureTimerNotice: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "timer")
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .foregroundStyle(Color(hex: "#FFB86B"))
            .background(Color.black.opacity(0.9), in: Capsule())
            .padding(.bottom, 6)
            .allowsHitTesting(false)
    }
}
