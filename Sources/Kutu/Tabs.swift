import AppKit
import SwiftUI

// MARK: - Ortak

private struct TranslucentKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Panelin arkasında sahne ya da cam var: kartlar koyu ve yarı saydam olsun.
    var translucentPanel: Bool {
        get { self[TranslucentKey.self] }
        set { self[TranslucentKey.self] = newValue }
    }
}

struct Card<Content: View>: View {
    @Environment(\.translucentPanel) private var translucent
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white.opacity(translucent ? 0.075 : 0.055))
            )
    }
}

struct CardTitle: View {
    let text: String
    var icon: String?
    var tint: Color = .white.opacity(0.6)

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(tint) }
            Text(text).font(.system(size: 12.5, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.92))
        }
    }
}

struct ConnectPrompt: View {
    let text: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(button)
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
        }
        .frame(maxHeight: .infinity, alignment: .center)
    }
}

/// Tarih biçimleri arayüz diline uysun.
var trLocale: Locale { Locale(identifier: Lang.isEnglish ? "en_US" : "tr_TR") }

func clock(_ d: Date) -> String {
    let f = DateFormatter()
    f.locale = trLocale
    f.dateFormat = "HH:mm"
    return f.string(from: d)
}

// MARK: - Etkinlik satırı

struct EventRow: View {
    let item: Agenda.Item
    let now: Date

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color(nsColor: item.color))
                .frame(width: 3, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Text(when)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
            if let url = item.joinURL, item.end > now, item.start.timeIntervalSince(now) < 30 * 60 {
                Button { NSWorkspace.shared.open(url) } label: {
                    Text(L("Katıl"))
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "#7EE0A1")))
                }
                .buttonStyle(.plain)
                .help(url.host ?? "")
            }
            if let badge {
                Text(badge)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(hex: "#FFB86B")))
            }
        }
    }

    private var when: String {
        let cal = Calendar.current
        let day = cal.isDateInToday(item.start) ? "" : (cal.isDateInTomorrow(item.start) ? L("Yarın ") : "")
        if item.allDay { return day + L("Tüm gün") }
        return day + clock(item.start) + " – " + clock(item.end)
    }

    private var badge: String? {
        guard !item.allDay else { return nil }
        if item.start <= now && item.end > now { return L("Şimdi") }
        let m = Int(item.start.timeIntervalSince(now) / 60)
        if m >= 0 && m < 60 { return L("%ld dk", max(1, m)) }
        return nil
    }
}

// MARK: - Ajanda: bugün, yapılacaklar, not

struct AgendaTab: View {
    @ObservedObject var c: NotchController
    @ObservedObject var store: Store
    @ObservedObject var agenda: Agenda
    @ObservedObject var dictation: Dictation
    @State private var showOldTodos = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 8) {
            if store.settings.cubbyyeSoyle {
                CaptureView(c: c, editor: c.capture, agenda: agenda)
            }
            HStack(spacing: 10) {
                VStack(spacing: 10) {
                    today
                    CountdownCard(store: store).frame(height: 122)
                }
                .frame(width: 250)
                todos
                note.frame(width: 290)
            }
            if store.settings.dunyaSaati {
                WorldClocksRow(identifiers: store.settings.dunyaSaatSehirleri)
            }
        }
    }

    private var today: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    CardTitle(text: L("Takvim"), icon: "calendar")
                    Spacer()
                    if store.settings.dunyaSaati { WorldClockButton(store: store) }
                    if agenda.calendarAllowed { CircleButton(icon: "arrow.up.right", help: L("Takvim'i aç")) { agenda.openCalendarApp() } }
                }
                if !agenda.calendarAllowed {
                    ConnectPrompt(text: L("Toplantıların burada dursun, başlamadan önce çentik haber versin."), button: L("Takvimi bağla")) { agenda.connectCalendar() }
                } else if agenda.events.isEmpty {
                    Text(L("Bugün ve yarın boş.")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        ScrollView { VStack(alignment: .leading, spacing: 7) { ForEach(agenda.events) { EventRow(item: $0, now: ctx.date) } } }
                            .scrollIndicators(.never)
                    }
                }
            }
        }
    }

    private var todos: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle(text: L("Yapılacaklar"), icon: "checklist")
                if !agenda.remindersAllowed {
                    ConnectPrompt(text: L("Apple Anımsatıcılar’daki işlerini burada gör."),
                                  button: L("Anımsatıcıları bağla")) { agenda.connectReminders() }
                } else {
                    let oldTodos = agenda.oldTodos
                    if agenda.todos.isEmpty, oldTodos.isEmpty {
                        Text(L("Gösterilecek iş yok.")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(agenda.todos) { TodoRow(todo: $0, agenda: agenda, onFocus: c.focusOn) }
                            if !oldTodos.isEmpty {
                                DisclosureGroup(L("Eski işler (%ld)", oldTodos.count), isExpanded: $showOldTodos) {
                                    ForEach(oldTodos) { TodoRow(todo: $0, agenda: agenda, onFocus: c.focusOn) }
                                }
                                .font(.system(size: 11.5))
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
        }
    }

    private var note: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    CardTitle(text: L("Not"), icon: "note.text")
                    Spacer()
                    LabeledChip(icon: copied ? "checkmark" : "doc.on.doc", title: copied ? L("Kopyalandı") : L("Kopyala"), active: copied) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(store.note, forType: .string)
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                    }
                    LabeledChip(icon: dictation.active ? "stop.fill" : "mic.fill", title: dictation.active ? L("Bitir") : L("Söyle"), active: dictation.active,
                                help: L("Konuş, yazıya dökülsün")) { dictation.toggle(language: store.settings.dil) }
                }
                TextEditor(text: $store.note)
                    .font(.system(size: 12.5)).scrollContentBackground(.hidden)
                    .overlay(alignment: .topLeading) {
                        if store.note.isEmpty && !dictation.active {
                            Text(L("Aklına geleni yaz. Kendiliğinden kaydedilir.")).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.5))
                                .padding(.leading, 5).allowsHitTesting(false)
                        }
                    }
                if dictation.active {
                    HStack(spacing: 6) {
                        Circle().fill(Color(hex: "#FF6B6B")).frame(width: 6, height: 6)
                        Text(dictation.partial.isEmpty ? L("Dinliyorum…") : dictation.partial).font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7)).lineLimit(1).truncationMode(.head)
                    }
                }
            }
        }
    }
}

struct TodoRow: View {
    let todo: Agenda.Todo
    let agenda: Agenda
    let onFocus: (Agenda.Todo) -> Void
    @State private var hover = false

    private var annual: Bool { todo.timing.annualYear != nil }

    private var dueLabel: String? {
        switch todo.timing.status {
        case let .today(hour?, minute): L("bugün %02ld.%02ld", hour, minute)
        case .today: L("bugün")
        case .upcoming(days: 1): L("yarın")
        case let .upcoming(days): L("%ld gün kaldı", days)
        case .overdue(days: 0): L("gecikti")
        case .overdue(days: 1): L("1 gün gecikti")
        case let .overdue(days): L("%ld gün gecikti", days)
        default: nil
        }
    }

    private var dueColor: Color {
        if case .overdue = todo.timing.status { return Color(hex: "#FF9F95") }
        return .white.opacity(0.65)
    }

    var body: some View {
        HStack(spacing: 8) {
            completionButton
            if !annual {
                Button(L("Odaklan")) { onFocus(todo) }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#7CC4FF"))
                    .buttonStyle(.plain)
            }
        }
    }

    private var completionButton: some View {
        Button { withAnimation(.snappy) { agenda.complete(todo) } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: hover ? (annual ? "eye.slash.circle" : "checkmark.circle") : "circle")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(hover ? 0.95 : 0.55))
                if let occasion = todo.timing.occasion {
                    Image(systemName: occasion == .birthday ? "birthday.cake.fill" : "heart.fill")
                        .font(.system(size: 11)).foregroundStyle(Color(hex: "#FF9F95")).accessibilityHidden(true)
                }
                Text(todo.title).font(.system(size: 12)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
                Spacer(minLength: 4)
                if let dueLabel {
                    Text(dueLabel).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(dueColor).fixedSize()
                }
            }
            .padding(.vertical, 2.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(annual ? L("Bu yıl için gizle") : L("Tıkla: tamamlandı"))
    }
}

// MARK: - Odak sekmesi

struct FocusTab: View {
    @ObservedObject var focus: Focus
    let screenTime: ScreenTime
    let agenda: Agenda

    var body: some View {
        HStack(spacing: 10) {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    CardTitle(text: L("Odak sayacı"), icon: "timer")
                    if let todo = focus.todo ?? focus.finishedTodo {
                        Text(todo.title).font(.system(size: 12)).lineLimit(1).help(todo.title)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 22) {
                        ring.frame(width: 138, height: 138)
                        controls
                    }
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 8)
                    Text(focus.completedToday == 0 ? L("Kalan süre, çentik kapalıyken de görünür.") : L("Bugün %ld tur bitti.", focus.completedToday))
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: 370)
            ScreenTimeCard(st: screenTime)
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.1), lineWidth: 9)
            Circle().trim(from: 0, to: focus.running ? focus.progress : 0)
                .stroke(focus.phase == .work ? Color(hex: "#FFB86B") : Color(hex: "#7EE0A1"), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90)).animation(.linear(duration: 1), value: focus.progress)
            VStack(spacing: 2) {
                Text(focus.running ? focus.remainingText : "\(focus.lastWorkMinutes):00").font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                if focus.running {
                    Text(focus.paused ? L("Duraklatıldı") : L(focus.phase.rawValue)).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    /// Dakikaya basmak başlatır; ayrıca bir "Başlat"a gerek kalmaz.
    @ViewBuilder private var controls: some View {
        if let todo = focus.finishedTodo {
            VStack(spacing: 8) {
                big(L("Tamamla"), "checkmark", prominent: true) { focus.completeTodo(in: agenda) }
                big(L("Bir tur daha"), "arrow.clockwise") { focus.start(todo: todo) }
            }
            .frame(width: 150)
        } else if focus.running {
            VStack(spacing: 8) {
                big(focus.paused ? L("Sürdür") : L("Duraklat"), focus.paused ? "play.fill" : "pause.fill", prominent: true) { focus.togglePause() }
                big(L("Bitir"), "stop.fill") { focus.stop() }
            }
            .frame(width: 150)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Kaç dakika?")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach([[15, 25], [50, 90]], id: \.self) { row in
                        GridRow { ForEach(row, id: \.self) { m in big(L("%ld dk", m), "play.fill", prominent: m == focus.lastWorkMinutes) { focus.start(minutes: m) } } }
                    }
                }
            }
            .frame(width: 168)
        }
    }

    private func big(_ t: String, _ icon: String, prominent: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 9.5, weight: .bold))
                Text(t).font(.system(size: 12, weight: .bold, design: .rounded)).fixedSize()
            }
            .foregroundStyle(prominent ? Color.black : .white.opacity(0.9))
            .frame(maxWidth: .infinity).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10).fill(prominent ? Color.white : Color.white.opacity(0.1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Ses / parlaklık çubuğu (notch'un hemen altında).
struct LevelBar: View {
    let level: Levels.Level

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).frame(width: 18)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule().fill(level.muted ? Color.white.opacity(0.35) : .white).frame(width: g.size.width * level.value)
                }
            }
            .frame(height: 5)
            Text(pct(Int((level.value * 100).rounded()))).font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit()).frame(width: 36, alignment: .trailing)
        }
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 16)
        .animation(.easeOut(duration: 0.12), value: level.value)
    }

    private var icon: String {
        if level.kind == .brightness { return level.value < 0.4 ? "sun.min.fill" : "sun.max.fill" }
        if level.muted { return "speaker.slash.fill" }
        return level.value < 0.34 ? "speaker.wave.1.fill" : (level.value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
    }
}

// MARK: - Kapalı notch: canlı bilgi

struct ClosedActivity: View {
    @ObservedObject var c: NotchController
    @ObservedObject var media: NowPlaying
    @ObservedObject var focus: Focus
    @ObservedObject var agenda: Agenda
    @ObservedObject var privacy: PrivacyWatch

    private var cubbyFixed: Bool { c.cubbyStaysOnRight && c.catOn }

    var body: some View {
        let side = c.leftSide
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    privacyCapsules
                    leftIcon
                    if cubbyFixed {
                        switch c.activity {
                        case .meeting, .offline, .charging, .lowBattery:
                            rightInfo
                        default:
                            EmptyView()
                        }
                    }
                }
                .fixedSize()
                .background(GeometryReader { g in
                    Color.clear.onAppear { c.leftNeeds(g.size.width) }.onChange(of: g.size.width) { _, w in c.leftNeeds(w) }
                })
                .padding(.leading, side > 30 ? 10 : 0)
                .frame(width: side, alignment: side > 30 ? .leading : .center)
                .clipped() // yer açılana kadar bir an bile kameranın altına taşmasın
                .overlay(alignment: .trailing) {
                    if c.showingClosedMusic, let source = c.closedMusicSource {
                        compactMusic(source)
                            .padding(.trailing, ClosedMusicLayout.trailing)
                    }
                }

                Color.clear.frame(width: c.metrics.width)

                Group {
                    if c.catInRight {
                        Color.clear // Cubby'yi NotchRoot çizer. Boş görünüm sağ yuvayı korur.
                    } else {
                        rightInfo
                    }
                }
                .padding(.trailing, 10)
                .frame(width: c.rightSide, alignment: .trailing)
                .frame(maxHeight: .infinity)
            }
            .frame(height: c.metrics.height)

            if c.showingMusicCard, let source = c.closedMusicSource {
                ClosedMusicCard(c: c, source: source, media: media)
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .transition(.swap)
            } else if c.snapPermissionNotice {
                SnapPermissionNotice().frame(height: 26)
            } else if let notice = privacy.muteNotice {
                MuteNoticeLabel(notice: notice).transition(.opacity)
            } else if c.showingSneak, c.effects.greeting == nil, let l = c.levels.shown {
                LevelBar(level: l).frame(height: 26).transition(.opacity)
            } else if c.showingSneak, let text = c.effects.greeting?.text ?? c.sneakText {
                Text(text)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(height: 26)
                    .transition(.opacity)
            } else if let lyric = c.lyricStrip {
                Text(lyric)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity)
                    .frame(height: 21)
            }
        }
        .opacity(side > 0 || c.showingSneak ? 1 : 0)
    }

    @ViewBuilder private var privacyCapsules: some View {
        if c.store.settings.kapaliGizlilik {
            if privacy.cameraOn {
                privacyCapsule("video.fill", "#30D158", L("Kamera"), labeled: privacy.cameraLabel)
            }
            if privacy.micMuted {
                privacyCapsule("mic.slash.fill", "#FF5C5C", L("Mikrofon kapalı"), labeled: false)
            } else if privacy.micOn {
                privacyCapsule("mic.fill", "#FF9F0A", L("Mikrofon"), labeled: privacy.micLabel)
            }
        }
        if c.awake.active {
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 9, weight: .bold))
                .foregroundStyle(Color(hex: "#FFB86B")).help(L("Uyanık tut açık"))
        }
    }

    private func privacyCapsule(_ icon: String, _ color: String, _ title: String, labeled: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            if labeled { Text(title) }
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(.black)
        .padding(.horizontal, 6)
        .frame(height: 18)
        .background(Color(hex: color), in: Capsule())
        .accessibilityLabel(title)
        .help(title)
    }

    @ViewBuilder private var leftIcon: some View {
        switch c.activity {
        case .timer:
            if let entry = c.captureTimers.next { CaptureTimerReadout(entry: entry) }
        case .focus where c.catInRight || focus.todo != nil || focus.finishedTodo != nil:
            focusTime
        case .match:
            if let m = c.matches.live {
                let homeScore = m.home.score ?? "0"
                HStack(spacing: 6) {
                    TeamLogo(id: m.home.id, abbr: m.home.abbr, size: 20)
                    Text(c.store.settings.skorGizle && !c.scoreHovered ? "•–•" : (cubbyFixed ? "\(homeScore)–\(m.away.score ?? "0")" : homeScore))
                        .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    if cubbyFixed {
                        TeamLogo(id: m.away.id, abbr: m.away.abbr, size: 20)
                    }
                }
                .help(cubbyFixed ? "\(m.home.name) – \(m.away.name)" : m.home.name)
            }
        case .music:
            Color.clear.frame(width: ClosedMusicLayout.width + ClosedMusicLayout.spacing,
                              height: ClosedMusicLayout.cover).accessibilityHidden(true)
        case .focus:
            Image(systemName: focus.phase == .work ? "timer" : "cup.and.saucer.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(focus.phase == .work ? Color(hex: "#FFB86B") : Color(hex: "#7EE0A1"))
        case .meeting:
            Image(systemName: "calendar")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(nsColor: agenda.upcoming?.color ?? .systemBlue))
        case .offline:
            Image(systemName: "wifi.slash")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: "#FF8A80"))
        case .download where !c.downloads.steam.items.isEmpty:
            if let game = c.downloads.steam.items.first {
                Label(game.paused ? L("%@ · Duraklatıldı", pct(Int(game.fraction * 100))) : pct(Int(game.fraction * 100)), systemImage: "gamecontroller.fill")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: "#7CC4FF"))
                    .help(game.name)
            }
        case .download:
            HStack(spacing: 4) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 12, weight: .bold))
                Text(pct(Int((c.downloads.items.map(\.fraction).min() ?? 0) * 100)))
                    .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
            }
            .foregroundStyle(Color(hex: "#7CC4FF"))
            .help(c.downloads.items.map(\.name).joined(separator: "\n"))
        case .agentDone:
            if let s = c.agents.unseen {
                HStack(spacing: 4) {
                    Image(systemName: s.status == .waiting ? "questionmark.circle.fill" : "checkmark.circle.fill").font(.system(size: 12, weight: .bold))
                    Text(s.tool.rawValue).font(.system(size: 11, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(s.status.color)
            }
        case .agentWorking:
            if let s = c.agents.working.first {
                TimelineView(.periodic(from: .now, by: 20)) { ctx in
                    HStack(spacing: 4) {
                        Image(systemName: "terminal.fill").font(.system(size: 10.5, weight: .bold))
                        Text(c.agents.working.count > 1 ? "×\(c.agents.working.count)" : AgentWatch.Session.duration(ctx.date.timeIntervalSince(s.since)))
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(s.status.color)
                }
            }
        case .charging:
            Image(systemName: "bolt.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: "#7EE0A1"))
        case .lowBattery:
            Image(systemName: "battery.25percent")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(hex: "#FF6B6B"))
        case .none:
            if c.showClosedWeather, let n = c.weather.now {
                HStack(spacing: 4) {
                    Image(systemName: Weather.symbol(n.code, day: n.isDay))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 11))
                    Text("\(Int(n.temp.rounded()))°")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
                .help(n.place)
            }
        }
    }

    private var focusTime: some View {
        let todo = focus.todo ?? focus.finishedTodo
        let title = todo.map { String($0.title.prefix(12)) }
        return Text([title, focus.finishedTodo == nil ? focus.remainingText : L("Odak bitti")].compactMap { $0 }.joined(separator: " · "))
            .lineLimit(1)
            .help(todo?.title ?? "")
            .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white.opacity(focus.paused ? 0.45 : 0.9))
    }

    @ViewBuilder private var rightInfo: some View {
        switch c.activity {
        case .match:
            if let m = c.matches.live {
                HStack(spacing: 6) {
                    Text(c.store.settings.skorGizle && !c.scoreHovered ? "" : (m.away.score ?? "0"))
                        .font(.system(size: 14, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    TeamLogo(id: m.away.id, abbr: m.away.abbr, size: 20)
                }
                .help(m.away.name)
            }
        case .focus:
            if focus.todo == nil, focus.finishedTodo == nil { focusTime }
        case .offline:
            Text(L("Bağlantı yok"))
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: "#FF8A80"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        case .charging, .lowBattery:
            Text(pct(c.power.percent))
                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(c.activity == .lowBattery ? Color(hex: "#FF6B6B") : Color(hex: "#7EE0A1"))
        case .meeting:
            TimelineView(.periodic(from: .now, by: 20)) { ctx in
                Text(meetingLabel(ctx.date))
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(hex: "#FFB86B"))
            }
        case .none, .music, .timer, .download, .agentDone, .agentWorking:
            Color.clear
        }
    }

    private func meetingLabel(_ now: Date) -> String {
        guard let e = agenda.upcoming else { return "" }
        if e.start <= now { return L("Şimdi") }
        return L("%ld dk", max(1, Int(ceil(e.start.timeIntervalSince(now) / 60))))
    }

    private func compactMusic(_ source: ClosedMusicSource) -> some View {
        Button(action: c.openClosedMusicSource) {
            HStack(spacing: ClosedMusicLayout.spacing) {
                ClosedMusicCover(source: source, image: c.closedMusicArtwork, size: ClosedMusicLayout.cover, radius: 6)
                MusicLayers(kind: .bars, tint: c.closedMusicTint, playing: c.closedMusicPlaying)
                    .frame(width: ClosedMusicLayout.bars, height: 16)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(source.title)
        .help(source.title)
    }
}

extension ClosedMusicSource {
    var title: String {
        switch self {
        case .track(let track): track.title
        case .radio(let station): station.name
        }
    }
}

private struct ClosedMusicCover: View {
    let source: ClosedMusicSource
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        switch source {
        case .track:
            MusicCover(image: image, size: size, radius: radius)
        case .radio:
            Image(systemName: "radio.fill")
                .font(.system(size: size * 0.48, weight: .bold))
                .frame(width: size, height: size)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: radius))
                .accessibilityHidden(true)
        }
    }
}

private struct MusicCover: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .accessibilityHidden(true)
    }
}

private struct ClosedMusicCard: View {
    @ObservedObject var c: NotchController
    let source: ClosedMusicSource
    @ObservedObject var media: NowPlaying

    var body: some View {
        HStack(spacing: 12) {
            Button(action: c.openClosedMusicSource) {
                ClosedMusicCover(source: source, image: c.closedMusicArtwork, size: 44, radius: 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityLabel(source.title)

            VStack(alignment: .leading, spacing: 3) {
                Button(action: c.openClosedMusicSource) {
                    Text(source.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                }
                .buttonStyle(.plain)
                .focusable(false)
                if case .track(let track) = source {
                    if !track.artist.isEmpty {
                        Text(track.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                    if track.duration > 0 {
                        MusicLayers(kind: .progress(duration: track.duration, position: c.closedMusicPosition, date: media.positionDate),
                                    tint: c.closedMusicTint, playing: media.playing)
                            .frame(height: 2)
                            .padding(.top, 2)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            switch source {
            case .radio:
                control("stop.fill", L("Radyoyu durdur"), action: c.radio.stop)
                    .disabled(c.radio.current == nil)
            case .track(let track):
                HStack(spacing: 4) {
                    control("backward.fill", L("Önceki"), action: media.previous)
                    control(media.playing ? "pause.fill" : "play.fill", media.playing ? L("Duraklat") : L("Çal"),
                            action: media.playPause)
                    control("forward.fill", L("Sonraki"), action: media.next)
                }
                .disabled(media.track?.identity != track.identity)
            }
        }
        .padding(.horizontal, 9)
    }

    private func control(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        CircleButton(icon: icon, help: label, minimumSize: 28, action: action)
            .focusable(false)
            .accessibilityLabel(label)
    }
}

private struct MusicLayers: NSViewRepresentable {
    enum Kind: Equatable {
        case bars
        case progress(duration: Double, position: Double, date: Date)
    }

    let kind: Kind
    let tint: ArtworkTint
    let playing: Bool

    func makeNSView(context: Context) -> MusicLayerView { MusicLayerView() }

    func updateNSView(_ view: MusicLayerView, context: Context) {
        view.update(kind: kind, tint: tint, playing: playing)
    }
}

/// Ekolayzır ve ilerleme Core Animation'da çizilir. Ses örneği alınmaz ve zamanlayıcı kurulmaz.
private final class MusicLayerView: NSView {
    private var kind = MusicLayers.Kind.bars
    private var tint = ArtworkTint.fallback
    private var playing = false
    private let bars = (0..<5).map { _ in CALayer() }
    private let fill = CALayer()
    private var barsPlaying = false
    private var powerObserver: NSObjectProtocol?
    private var motionObserver: NSObjectProtocol?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer = CALayer()
        bars.forEach { layer?.addSublayer($0) }
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        layer?.addSublayer(fill)
        powerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }
        motionObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                                                           object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        if let powerObserver { NotificationCenter.default.removeObserver(powerObserver) }
        if let motionObserver { NSWorkspace.shared.notificationCenter.removeObserver(motionObserver) }
    }

    func update(kind: MusicLayers.Kind, tint: ArtworkTint, playing: Bool) {
        guard kind != self.kind || tint != self.tint || playing != self.playing else { return }
        self.kind = kind
        self.tint = tint
        self.playing = playing
        needsLayout = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let motionAllowed = window != nil && !ProcessInfo.processInfo.isLowPowerModeEnabled
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch kind {
        case .bars:
            layoutBars(motionAllowed: motionAllowed)
            barsPlaying = motionAllowed && playing
        case let .progress(duration, position, date):
            layoutProgress(duration: duration, position: position, date: date, animate: motionAllowed && playing)
        }
        CATransaction.commit()
    }

    private func layoutBars(motionAllowed: Bool) {
        let animate = motionAllowed && playing
        let settle = motionAllowed && !playing && barsPlaying
        let pitch = bounds.width / 5
        let width = pitch * 0.57
        for (i, bar) in bars.enumerated() {
            let previousScale = bar.presentation()?.transform.m22
            if !animate { bar.removeAnimation(forKey: "ritim") }
            bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
            bar.position = CGPoint(x: pitch * (CGFloat(i) + 0.5), y: bounds.midY)
            bar.cornerRadius = width / 2
            bar.backgroundColor = tint.cgColor
            bar.transform = CATransform3DMakeScale(1, 0.20, 1)
            if settle, let previousScale {
                let lower = CABasicAnimation(keyPath: "transform.scale.y")
                lower.fromValue = previousScale
                lower.duration = 0.16
                lower.timingFunction = CAMediaTimingFunction(name: .easeOut)
                bar.add(lower, forKey: "dur")
            }
            if !motionAllowed { bar.removeAnimation(forKey: "dur") }
            guard animate, bar.animation(forKey: "ritim") == nil else { continue }
            bar.removeAnimation(forKey: "dur")
            let move = CAKeyframeAnimation(keyPath: "transform.scale.y")
            let peak = [0.64, 0.87, 1.0, 0.78, 0.62][i]
            move.values = [0.20, peak, 0.34, peak * 0.79, 0.20]
            move.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 4)
            move.duration = 0.62 + Double(i) * 0.09
            move.repeatCount = .infinity
            bar.add(move, forKey: "ritim")
        }
    }

    private func layoutProgress(duration: Double, position: Double, date: Date, animate: Bool) {
        layer?.backgroundColor = CGColor(gray: 1, alpha: 0.15)
        layer?.cornerRadius = bounds.height / 2
        layer?.masksToBounds = true
        let elapsed = playing ? max(0, Date().timeIntervalSince(date)) : 0
        let fraction = min(1, max(0, (position + elapsed) / duration))
        fill.removeAllAnimations()
        fill.backgroundColor = tint.cgColor
        fill.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
        fill.position = CGPoint(x: 0, y: bounds.midY)
        fill.transform = CATransform3DMakeScale(animate ? 1 : fraction, 1, 1)
        guard animate, fraction < 1 else { return }
        let move = CABasicAnimation(keyPath: "transform.scale.x")
        move.fromValue = fraction
        move.toValue = 1
        move.duration = duration * (1 - fraction)
        fill.add(move, forKey: "ilerleme")
    }
}
