import AppKit
import Combine
import SwiftUI

struct NotchMetrics: Equatable {
    var hasNotch: Bool
    var width: CGFloat
    var height: CGFloat

    static func of(_ s: NSScreen) -> NotchMetrics {
        let top = s.safeAreaInsets.top
        if top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            return NotchMetrics(hasNotch: true, width: s.frame.width - l.width - r.width, height: top)
        }
        // Çentiksiz ekran: menü çubuğunun ortasında sahte bir çentik.
        let bar = s.frame.maxY - s.visibleFrame.maxY
        return NotchMetrics(hasNotch: false, width: 170, height: bar > 10 ? bar : 24)
    }
}

struct ClosedNotchSides: Equatable {
    let left: CGFloat
    let right: CGFloat

    init(leftNeed: CGFloat, rightNeed: CGFloat, minimum: CGFloat = 0) {
        let leftNeed = max(leftNeed, minimum / 2, minimum - max(96, rightNeed))
        left = max(leftNeed, rightNeed)
        right = max(min(leftNeed, 96), rightNeed)
    }

    var shift: CGFloat { (right - left) / 2 }

    static func frame(size: CGSize, shift: CGFloat, screen: CGRect) -> CGRect {
        CGRect(x: screen.midX + shift - size.width / 2, y: screen.maxY - size.height,
               width: size.width, height: size.height)
    }
}

enum ClosedMusicSource: Equatable {
    case track(Track)
    case radio(RadioStation)
}

enum ClosedMusicVisibility {
    static let grace: TimeInterval = 30

    static func isVisible(playing: Bool, radioPlaying: Bool, stoppedFor: TimeInterval?, pointerInside: Bool) -> Bool {
        playing || radioPlaying || (stoppedFor.map { $0 < grace || pointerInside } ?? false)
    }
}

enum ClosedMusicLayout {
    static let cover: CGFloat = 22
    static let bars: CGFloat = 24
    static let spacing: CGFloat = 5
    static let trailing: CGFloat = 13
    static let width = cover + spacing + bars
}

/// Üst köşeleri içe kıvrık, alt köşeleri yuvarlak çentik biçimi.
struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat
    var displayScale: CGFloat = 2

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var path = outline(in: rect, includeTop: true)
        path.closeSubpath()
        return path
    }

    // Çizgi, üst içbükey kıvrımların bittiği yerden başlar.
    func edge(in rect: CGRect) -> Path { outline(in: rect, includeTop: false) }

    static let edgeFade: CGFloat = 10

    private func outline(in rect: CGRect, includeTop: Bool) -> Path {
        let halfPixel = 0.5 / max(1, displayScale)
        let left = rect.minX + halfPixel
        let right = rect.maxX - halfPixel
        let upper = rect.minY - halfPixel
        let lower = rect.maxY - halfPixel
        let t = max(0, min(top, (right - left) / 4, rect.height / 2))
        let b = max(0, min(bottom, (right - left - 2 * t) / 2, rect.height - t))
        let leftWall = left + t
        let rightWall = right - t
        let edgeTop = upper + t
        let k: CGFloat = 0.55228475
        var path = Path()
        if includeTop {
            path.move(to: CGPoint(x: left, y: upper))
            path.addCurve(to: CGPoint(x: leftWall, y: edgeTop),
                          control1: CGPoint(x: left + k * t, y: upper),
                          control2: CGPoint(x: leftWall, y: edgeTop - k * t))
        } else {
            path.move(to: CGPoint(x: leftWall, y: edgeTop))
        }
        path.addLine(to: CGPoint(x: leftWall, y: lower - b))
        path.addCurve(to: CGPoint(x: leftWall + b, y: lower),
                      control1: CGPoint(x: leftWall, y: lower - (1 - k) * b),
                      control2: CGPoint(x: leftWall + (1 - k) * b, y: lower))
        path.addLine(to: CGPoint(x: rightWall - b, y: lower))
        path.addCurve(to: CGPoint(x: rightWall, y: lower - b),
                      control1: CGPoint(x: rightWall - (1 - k) * b, y: lower),
                      control2: CGPoint(x: rightWall, y: lower - (1 - k) * b))
        path.addLine(to: CGPoint(x: rightWall, y: edgeTop))
        if includeTop {
            path.addCurve(to: CGPoint(x: right, y: upper),
                          control1: CGPoint(x: rightWall, y: edgeTop - k * t),
                          control2: CGPoint(x: right - k * t, y: upper))
        }
        return path
    }

}

final class NotchPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?
    var keyEquivalentHandler: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if permissionCard == nil, keyEquivalentHandler?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
    var permissionCard: UUID?
    var permissionClickReady: (TimeInterval) -> Bool = { _ in false }
    private var permissionMouseDown: UUID?

    override var canBecomeKey: Bool { permissionCard == nil }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if let permissionCard {
            switch event.type {
            case .keyDown, .keyUp: return
            case .leftMouseDown:
                guard permissionClickReady(event.timestamp) else { permissionMouseDown = nil; return }
                permissionMouseDown = permissionCard
            case .leftMouseUp:
                let startedOnCard = permissionMouseDown == permissionCard
                permissionMouseDown = nil
                guard startedOnCard else { return }
            default: break
            }
        }
        if event.type == .keyDown, keyHandler?(event) == true { return }
        super.sendEvent(event)
    }
}

@MainActor
final class NotchController: ObservableObject {
    let store = Store.shared
    let claudePermissions = ClaudePermissionCards()
    let prompter: Prompter
    let voice = Voice()
    let media = NowPlaying()
    let musicRhythm = MusicRhythm()
    let radio = Radio()
    let effects = NotchEffects()
    let agenda = Agenda()
    let capture = CaptureEditor()
    let captureTimers = CaptureTimers()
    let focus = Focus()
    let privacy = PrivacyWatch()
    let windowSnap = WindowSnap()
    let dictation = Dictation()
    let shelf = Shelf()
    let clipboard = ClipboardHistory(settings: Store.shared.settings)
    let clipboardKeyboard = ClipboardKeyboard()
    @Published var clipboardKeyboardOpen = false
    private var clipboardWaitForMouseExit = false
    let power = Power()
    let mirror = Mirror()
    let weather = Weather()
    let market = Market()
    let stockQuotes = StockQuotes()
    let matches = Matches()
    private let matchReminder = MatchReminder()
    let closedLyrics = ClosedLyrics()
    @Published private(set) var scoreHovered = false
    let daily = Daily()
    let cleaner = Cleaner()
    let location = Location()
    let volumes = Volumes()
    let awake = KeepAwake()
    let audio = AudioOutputs()
    let network = NetworkWatch()
    let screenshots = Screenshots()
    let ai = AIUsage()
    let screenTime = ScreenTime()
    let agents = AgentWatch()
    let downloads = Downloads()
    let levels = Levels()
    let picker = ScreenPick()
    private var eyeMinutes = 0
    private var eyeTimer: Timer?
    /// Hızlı yakala alanına odaklanma isteği (⌃⌥N).
    @Published private(set) var captureRequest = 0
    /// Kısayolla açıldı: fare bir kez girip çıkınca kendiliğinden kapanır.
    private var autoPinned = false

    @Published var tab: PanelTab = PanelTab(rawValue: UserDefaults.standard.string(forKey: "sekme") ?? "") ?? .ana {
        didSet {
            UserDefaults.standard.set(tab.rawValue, forKey: "sekme")
            if tab != .pano, clipboardKeyboardOpen {
                clipboardKeyboardOpen = false
                clipboardKeyboard.cancel()
            }
        }
    }
    @Published private(set) var hovering = false
    @Published var pinned = false
    /// Ayarlar ayrı pencere değil, panelin içinde açılır.
    @Published var settingsOpen = false
    /// "Ekrandan yazı al"ın ne olduğunu anlatan ilk ekran.
    @Published var pickIntro = false
    /// "Tıklayınca aç" modunda notch'a tıklandı.
    @Published private(set) var clickOpened = false
    /// Kapalı çentiğin altında kısa süre görünen durum yazısı.
    @Published private(set) var sneakText: String?
    @Published private(set) var snapPermissionNotice = false
    private var snapPermissionWork: DispatchWorkItem?
    @Published private var musicCardOpen = false
    @Published private(set) var closedMusicSource: ClosedMusicSource?
    private var musicStoppedAt: TimeInterval?
    private var musicExpiryWork: DispatchWorkItem?
    private var musicCardWork: DispatchWorkItem?
    private var musicCardHovered = false
    private var musicPressWork: DispatchWorkItem?
    private var musicPressPoint: CGPoint?
    private var musicPressOpenedCard = false
    private var partyUntil = Date.distantPast
    /// Mac'in başındaki kişi uzaklaştı: 5 dk klavye/fare yok.
    @Published private(set) var away = false
    @Published private var cubbyHour = Calendar.current.component(.hour, from: Date())
    private var moodTimer: Timer?
    private var goalUntil = Date.distantPast
    /// Öndeki uygulamanın türü; macOS değişince haber verir, sorgu yok.
    @Published private var frontKind = AppKind.of(NSWorkspace.shared.frontmostApplication)
    private var sneakWork: DispatchWorkItem?
    private var lastTrackKey: Track.Identity?
    private var swipeAcc: CGFloat = 0
    private var lastSwipe = Date.distantPast
    @Published private(set) var metrics: NotchMetrics

    private(set) var panel: NotchPanel!
    private(set) var screen: NSScreen?
    private var lastGazeUpdate: TimeInterval = -.infinity
    private var monitors: [Any] = []
    private var snapMonitors: [Any] = []
    private var enterWork: DispatchWorkItem?
    private var leaveWork: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()

    static let windowSize = CGSize(width: 940, height: 500)
    static let openSize = CGSize(width: 860, height: 404)
    /// Sekme ipucu görünürken panel bu kadar uzar; içerik yerinden oynamaz.
    static let tipHeight: CGFloat = 52

    /// Açıklaması görülüp kapatılmış sekmeler.
    @Published private(set) var seenTips: Set<String> = Set((UserDefaults.standard.string(forKey: "gorulenIpuclari") ?? "").split(separator: ",").map(String.init))

    var showTip: Bool { !seenTips.contains(tab.rawValue) && picker.pick == nil && !settingsOpen && !pickIntro }

    /// Sekme içeriğinin yerine başka bir şey mi açık?
    var overlayOpen: Bool { mirror.visible || picker.pick != nil || settingsOpen || pickIntro }

    func closeOverlays() {
        mirror.visible = false
        picker.close()
        settingsOpen = false
        pickIntro = false
    }

    func markTipSeen(_ t: PanelTab) {
        seenTips.insert(t.rawValue)
        UserDefaults.standard.set(seenTips.sorted().joined(separator: ","), forKey: "gorulenIpuclari")
    }

    init() {
        let s = NotchController.pickScreen()
        screen = s
        metrics = s.map(NotchMetrics.of) ?? NotchMetrics(hasNotch: false, width: 170, height: 24)
        prompter = Prompter(store: Store.shared)
        if tab == .piyasa && !store.settings.piyasaSekmesi { tab = .ana }
        voice.onWords = { [weak self] w in self?.prompter.hear(w) }
        voice.onTaskBoundary = { [weak self] in self?.prompter.taskBoundary() }
        prompter.onFollowChange = { [weak self] in self?.restartVoice() }
        windowSnap.onPermissionMissing = { [weak self] in self?.showSnapPermissionNotice() }
        privacy.flash = { [weak self] in self?.flash($0, seconds: $1) }
        privacy.ownMicInUse = { [weak self] in
            guard let self else { return false }
            return self.voice.listening || self.dictation.voice.listening
        }
        privacy.onMeetingApps = { [weak self] apps in
            guard let self else { return }
            self.media.meetingMusic.update(apps, media: self.media)
        }
        // Sesli not nota yazılır (düğmenin adı ve yeri bu); komut için "Cubby'ye söyle" kutusuna yazılır.
        dictation.onCommit = { [weak self] text in
            guard let self else { return }
            let note = self.store.note
            self.store.note = note.isEmpty ? text : note + (note.hasSuffix("\n") ? "" : "\n") + text
        }
        captureTimers.onFinish = { [weak self] text in
            guard let self, self.store.settings.kapaliSayac else { return }
            self.flash(text, seconds: 6, whileHovering: true)
        }
        // Kapalı notch'taki canlı bilgiler bunlara bağlı: değişince yeniden çiz.
        for o in [media.objectWillChange, agenda.objectWillChange, captureTimers.objectWillChange, focus.objectWillChange, privacy.objectWillChange, windowSnap.objectWillChange, power.objectWillChange, matches.objectWillChange, awake.objectWillChange, network.objectWillChange, weather.objectWillChange, agents.objectWillChange, downloads.objectWillChange, downloads.steam.objectWillChange, radio.objectWillChange, effects.objectWillChange, levels.objectWillChange] {
            o.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        }
        agents.onAttention = { [weak self] s in
            guard let self else { return }
            let name = s.name
            self.flash(s.status == .waiting ? L("%@ seni bekliyor", name) : L("%@ bitti", name), seconds: 5)
            if s.status == .idle { self.party(seconds: 4) }
        }
        ai.onLow = { [weak self] left in self?.flash(L("Claude limitinin %@ kadarı kaldı", pct(left)), seconds: 6) }
        downloads.onDone = { [weak self] name in self?.flash(name.isEmpty ? L("İndirme bitti") : L("İndi: %@", name), seconds: 4) }
        levels.canShow = { [weak self] in self.map { !$0.expanded && !$0.prompter.active } ?? false }
        picker.onReady = { [weak self] in self?.openForPick() }
        picker.onNeedsPermission = { [weak self] in self?.flash(L("Ekran Kaydı iznini ver, sonra Cubby'yi yeniden aç"), seconds: 6) }
        matches.teams = { Store.shared.settings.takimlar }
        matches.$list.combineLatest(store.$settings.removeDuplicates {
            $0.takimlar == $1.takimlar && $0.macUyari == $1.macUyari
        })
            .sink { [weak self] matches, settings in
                self?.matchReminder.schedule(matches, settings: settings) { [weak self] match in
                    let minutes = max(1, Int(ceil(match.date.timeIntervalSinceNow / 60)))
                    self?.flash(L("%@ – %@ · Maça %ld dk", match.home.abbr, match.away.abbr, minutes),
                                seconds: 6, whileHovering: true)
                }
            }
            .store(in: &bag)
        closedLyrics.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        closedLyrics.watch(controller: self)
        screenshots.onNew = { [weak self] _ in self?.flash(L("Ekran görüntüsü çentikte · tıkla, kopyala"), seconds: 2.5) }
        if MusicDemo.active == nil { location.configure(enabled: store.settings.konumdanHava) }
        updateWeather()
        location.$fix.combineLatest(location.$denied, location.$failedAt)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateWeather() }
            .store(in: &bag)
        store.$settings
            .removeDuplicates { $0.konumdanHava == $1.konumdanHava && $0.sehir == $1.sehir && $0.arayuzDili == $1.arayuzDili }
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] settings in
                guard let self, MusicDemo.active == nil else { return }
                self.location.configure(enabled: settings.konumdanHava)
                self.updateWeather()
                if self.expanded { self.location.check() }
            }
            .store(in: &bag)
        Publishers.CombineLatest4($hovering, $clickOpened, $pinned, prompter.$active)
            .combineLatest(windowSnap.$dragging)
            .map { [weak self] state, dragging in
                guard let self else { return false }
                let (hovering, clicked, pinned, prompterActive) = state
                return !prompterActive && !dragging && (pinned || (hovering && (clicked || self.opensOnHover)))
            }
            .removeDuplicates()
            .sink { [weak self] opened in
                guard opened else { return }
                self?.checkWeather()
                self?.agents.markSeen()
            }
            .store(in: &bag)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.checkWeather() }
            .store(in: &bag)
        matches.$goal
            .compactMap { $0 }
            .sink { [weak self] g in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard self?.store.settings.skorGizle == false else { return }
                        self?.goalUntil = Date().addingTimeInterval(8)
                        self?.party(seconds: 8)
                        self?.flash(g.text, seconds: 6)
                        if let self { self.effects.celebrate(in: self) }
                    }
                }
            }
            .store(in: &bag)
        // Rafa dosya gelince Cubby sevinir.
        shelf.$items
            .map(\.count)
            .scan((0, 0)) { ($0.1, $1) }
            .dropFirst()
            .sink { [weak self] old, new in
                guard new > old else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.party(seconds: 3) } }
            }
            .store(in: &bag)
        // Cubby kimse yokken uyur, saat değişince eşyasını yeniler.
        let mt = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
                if self.away != (idle > 300) { self.away = idle > 300 }
                let hour = Calendar.current.component(.hour, from: Date())
                if self.cubbyHour != hour { self.cubbyHour = hour }
            }
        }
        if mt.tolerance == 0 { mt.tolerance = min(2, mt.timeInterval * 0.2) }
        RunLoop.main.add(mt, forMode: .common)
        moodTimer = mt
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] n in
                let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    // Cubby'ye ya da masaüstüne (Finder) tıklamak yapılan işi değiştirmez.
                    guard let self, app?.processIdentifier != getpid(), app?.bundleIdentifier != "com.apple.finder" else { return }
                    let kind = AppKind.of(app)
                    if kind != self.frontKind { self.frontKind = kind }
                }
            }
            .store(in: &bag)
        store.$settings
            .map { $0.kedi && $0.cubbyGiyinsin && $0.muzikTuruGiysi }
            .removeDuplicates()
            .sink { [weak self] enabled in self?.media.configureGenreLookup(enabled: enabled) }
            .store(in: &bag)
        lastTrackKey = media.track?.identity
        media.$track
            .sink { [weak self] t in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.trackChanged(t) } }
            }
            .store(in: &bag)
        media.$playing.removeDuplicates().combineLatest(radio.$playing.removeDuplicates())
            .sink { [weak self] playing, radioPlaying in
                self?.musicPlaybackChanged(playing: playing, radioPlaying: radioPlaying)
                DispatchQueue.main.async { self?.mouseMoved(userMoved: false) }
            }
            .store(in: &bag)
    }

    private func trackChanged(_ t: Track?) {
        let key = t?.identity
        guard key == media.track?.identity else { return }
        // Çalar kapandı ya da tamamen durdu: duraklatmadaki 30 sn beklemeye gerek yok, hemen kalksın.
        if t == nil, !radio.playing, case .track = closedMusicSource {
            musicExpiryWork?.cancel()
            musicExpiryWork = nil
            musicStoppedAt = nil
            closedMusicSource = nil
            hideMusicCard()
        }
        if media.playing {
            musicPlaybackChanged(playing: true, radioPlaying: radio.playing)
        }
        defer { lastTrackKey = key }
        guard let key, key != lastTrackKey, media.playing, !expanded, !hovering, !prompter.active,
              store.settings.sarkiAdiGoster, !radio.playing else { return }
        showMusicCard()
    }

    private func musicPlaybackChanged(playing: Bool, radioPlaying: Bool) {
        let source: ClosedMusicSource?
        if radioPlaying, let station = radio.current {
            source = .radio(station)
        } else if playing, let track = media.track {
            source = .track(track)
        } else {
            source = nil
        }
        if playing || radioPlaying {
            if let source, source != closedMusicSource { closedMusicSource = source }
            musicStoppedAt = nil
            musicExpiryWork?.cancel()
            musicExpiryWork = nil
            return
        }
        guard closedMusicSource != nil, musicStoppedAt == nil else { return }
        let stoppedAt = ProcessInfo.processInfo.systemUptime
        musicStoppedAt = stoppedAt
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.musicStoppedAt == stoppedAt else { return }
            self.musicExpiryWork = nil
            self.mouseMoved(userMoved: false)
        }
        musicExpiryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + ClosedMusicVisibility.grace, execute: work)
    }

    private func expireMusicIfNeeded(at point: CGPoint) {
        guard let musicStoppedAt, musicExpiryWork == nil else { return }
        let pointerInside = screen.map {
            ClosedNotchSides.frame(size: shapeSize(), shift: closedShift, screen: $0.frame).contains(point)
        } ?? false
        guard
              !ClosedMusicVisibility.isVisible(playing: media.playing, radioPlaying: radio.playing,
                  stoppedFor: ProcessInfo.processInfo.systemUptime - musicStoppedAt, pointerInside: pointerInside)
        else { return }
        self.musicStoppedAt = nil
        closedMusicSource = nil
        hideMusicCard()
    }

    private func showMusicCard() {
        guard activity == .music, closedMusicSource != nil, !expanded, !prompter.active,
              claudePermissions.current == nil else { return }
        sneakWork?.cancel()
        sneakText = nil
        musicCardOpen = true
        if !musicCardHovered { dismissMusicCard(after: 4) }
        mouseMoved(userMoved: false)
    }

    private func hideMusicCard() {
        musicCardWork?.cancel()
        musicCardWork = nil
        musicCardHovered = false
        musicCardOpen = false
    }

    private func dismissMusicCard(after seconds: Double) {
        musicCardWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.hideMusicCard()
            self?.mouseMoved(userMoved: false)
        }
        musicCardWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func openClosedMusicSource() {
        switch closedMusicSource {
        case .track(let track): media.openApp(for: track)
        case .radio: openPanel(.ana, toggle: false, takeKeyboard: false)
        case nil: break
        }
    }

    func flash(_ text: String, seconds: Double, whileHovering: Bool = false) {
        guard whileHovering || !hovering, !prompter.active else { return }
        hideMusicCard()
        sneakText = text
        dismissSneak(after: seconds)
    }

    private func showSnapPermissionNotice() {
        snapPermissionWork?.cancel()
        snapPermissionNotice = true
        let work = DispatchWorkItem { [weak self] in
            self?.snapPermissionNotice = false
            self?.mouseMoved(userMoved: false)
        }
        snapPermissionWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
        mouseMoved(userMoved: false)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func dismissSneak(after seconds: Double) {
        sneakWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.sneakText = nil
                self?.mouseMoved(userMoved: false)
            }
        }
        sneakWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Boştayken kapalı notch'ta hava (sol) gösterilsin mi?
    var showClosedWeather: Bool { store.settings.kapaliHava && activity == .none && weather.now != nil }

    // MARK: Cubby

    var catOn: Bool { store.settings.kedi }

    /// Cubby'nin yüksekliği: çentiğe göre, alt kenara oturur.
    var closedMascotHeight: CGFloat { max(18, min(28, metrics.height - 7)) }

    /// Panel açılınca da yerinde kalır; kapalıyken yalnız sağ yuva başka bilgiye lazımsa çekilir.
    var catVisible: Bool { !windowSnap.dragging && catOn && !prompter.active && (expanded || catInRight) }

    /// Kapalıyken sağ yuva Cubby'nin mi?
    var catInRight: Bool { Self.catInRight(activity: activity, fixed: cubbyStaysOnRight, catOn: catOn) }

    nonisolated static func catInRight(activity: Activity, fixed: Bool, catOn: Bool) -> Bool {
        catOn && (fixed || [.none, .music, .focus, .download, .agentDone, .agentWorking].contains(activity))
    }

    private func party(seconds: Double) {
        partyUntil = Date().addingTimeInterval(seconds)
        objectWillChange.send()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.1) { [weak self] in
            MainActor.assumeIsolated { self?.objectWillChange.send() }
        }
    }

    var catMood: MascotMood {
        if away { return .sleep }
        if !store.settings.skorGizle, Date() < goalUntil { return .happy }
        if radio.playing || media.playing { return .music }
        if Date() < partyUntil { return .happy }
        if focus.running, focus.phase == .work { return .focus }
        return .idle
    }

    var catLook: CubbyLook {
        let date = Date(), w = weather.now
        let look = CubbyLook.choose(.init(
            mood: catMood, skin: store.settings.cubbySkin, dressUp: store.settings.cubbyGiyinsin,
            fixed: store.settings.cubbySabit.compactMap(CubbyItem.init), seed: Int(date.timeIntervalSince1970 / 3600), app: frontKind,
            feast: Feast.on(date, turkey: Locale.current.region?.identifier == "TR"),
            birthday: agenda.hasBirthdayToday,
            goal: !store.settings.skorGizle && date < goalUntil, match: matches.live != nil && !store.settings.takimlar.isEmpty,
            camera: privacy.cameraOn, mic: privacy.micOn, lowBattery: power.low, downloading: !downloads.items.isEmpty,
            agentWorking: !agents.working.isEmpty, hour: cubbyHour,
            temp: w?.temp, weatherCode: w?.code, genre: store.settings.muzikTuruGiysi && !radio.playing ? media.track?.genre : nil))
        guard !downloads.steam.items.isEmpty else { return look }
        return CubbyLook(mood: look.mood, items: look.items.filter { $0.slot != .hand } + [.joystick], skin: look.skin)
    }

    // MARK: Kapalıyken canlı bilgi

    enum Activity: Equatable, CaseIterable { case none, music, meeting, focus, timer, charging, lowBattery, match, offline, download, agentDone, agentWorking }

    var activity: Activity {
        let s = store.settings
        if MusicDemo.match, matches.live != nil { return .match }
        if MusicDemo.active != nil, s.kapaliMuzik, media.track != nil { return .music }
        return Self.closedActivity { activity in
            switch activity {
            case .offline: s.kapaliInternet && !network.online
            case .meeting: s.kapaliToplanti && agenda.upcoming != nil
            case .agentDone: s.kapaliAjan && agents.unseen != nil
            case .charging: s.kapaliPil && power.justPlugged
            case .match: s.kapaliMac && matches.live != nil && !s.takimlar.isEmpty
            case .focus: s.kapaliOdak && (focus.running || focus.finishedTodo != nil)
            case .lowBattery: s.kapaliPil && power.low
            case .download: !downloads.items.isEmpty || !downloads.steam.items.isEmpty
            case .music: s.kapaliMuzik && closedMusicSource != nil
            case .agentWorking: s.kapaliAjan && !agents.working.isEmpty
            case .timer: s.kapaliSayac && captureTimers.next != nil
            case .none: false
            }
        }
    }

    var showingMusicCard: Bool {
        musicCardOpen && !expanded && !prompter.active && claudePermissions.current == nil
            && !snapPermissionNotice && privacy.muteNotice == nil && !showingLevel
            && effects.greeting == nil && activity == .music
    }

    var showingClosedMusic: Bool {
        activity == .music && !expanded && !prompter.active && claudePermissions.current == nil && !showingMusicCard
    }

    var closedMusicPlaying: Bool {
        if case .radio = closedMusicSource { return radio.playing }
        return media.playing
    }

    var closedMusicArtwork: NSImage? {
        media.track == nil ? media.stoppedArtwork : media.artwork
    }

    var closedMusicTint: ArtworkTint {
        if case .radio = closedMusicSource { return .fallback }
        return (media.track == nil ? media.stoppedArtworkTint : media.dominantArtworkTint) ?? .fallback
    }

    var closedMusicPosition: Double {
        media.track == nil ? media.stoppedPosition : media.positionAt
    }

    private var regularSneak: Bool { sneakText != nil || showingLevel || effects.greeting != nil }
    var showingSneak: Bool { (regularSneak || snapPermissionNotice || privacy.muteNotice != nil) && !expanded && !prompter.active }
    var showingLevel: Bool { levels.shown != nil }
    var lyricStrip: String? {
        guard store.settings.sozSeridi, !expanded, !prompter.active, !radio.playing,
              !showingSneak, !showingMusicCard, case .track = closedMusicSource else { return nil }
        return closedLyrics.line
    }

    /// Sol yuvadaki küçük durum işaretleri (kamera, mikrofon, uyanık).
    var privacyAlert: Bool { (store.settings.kapaliGizlilik && (privacy.cameraOn || privacy.micOn || privacy.micMuted)) || awake.active }

    private var closedSides: ClosedNotchSides {
        let base: CGFloat = activity != .none || showingMusicCard || (regularSneak && showingSneak) ? 74 :
            (showClosedWeather ? 62 : (catOn ? 52 : (privacyAlert ? 24 : 0)))
        let left = Self.side(base: base, left: leftWidth, limit: privacyAlert ? 230 : 170)
        let right = catInRight ? max(45, ceil(closedMascotHeight * CubbyLive.aspect) + 12) : base
        let minimum: CGFloat = snapPermissionNotice ? 410 : (showingMusicCard ? 340 : 0)
        let extra = max(0, minimum - metrics.width - 2 * radii().top)
        return ClosedNotchSides(leftNeed: left, rightNeed: right, minimum: extra)
    }

    var leftSide: CGFloat { closedSides.left }
    var rightSide: CGFloat { closedSides.right }
    /// Kamera, biçim yana doğru genişlediğinde ekranın ortasında kalır.
    var closedShift: CGFloat { expanded || prompter.active || claudePermissions.current != nil ? 0 : closedSides.shift }

    /// Soldaki yazının gerçek genişliği (fincan + simge + "1 sa 12 dk" uzun olabiliyor).
    @Published private var leftWidth: CGFloat = 0

    func leftNeeds(_ w: CGFloat) {
        let r = w.rounded(.up)
        // Sayaç her değiştiğinde çentik titremesin: küçülürken 12 noktaya kadar bekle.
        guard r > leftWidth || r < leftWidth - 12 else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { self.leftWidth = r } }
    }

    /// İçerik + kenar payı (10) + kameraya boşluk (8). Yan alan içerikten dar olamaz.
    nonisolated static func side(base: CGFloat, left: CGFloat, limit: CGFloat = 170) -> CGFloat {
        base == 0 ? 0 : max(base, min(limit, left + 18))
    }

    static func pickScreen() -> NSScreen? {
        let screens = NSScreen.screens
        return screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? screens.first
    }

    // MARK: Biçim

    private var introHover = false
    var introCubbyVisible = false

    var opensOnHover: Bool { introHover || store.settings.acilma != "tik" }

    var expanded: Bool {
        claudePermissions.current == nil && (windowSnap.dragging || (hovering && (opensOnHover || clickOpened)) || pinned) && !prompter.active
    }

    func shapeSize() -> CGSize {
        let s = store.settings
        if prompter.active {
            let w = max(metrics.width + 150, s.panelGenislik)
            var h = metrics.height + s.panelYukseklik
            if hovering { h += 40 }
            return CGSize(width: w, height: h)
        }
        if let request = claudePermissions.current {
            return CGSize(width: ClaudePermissionCard.width, height: metrics.height + (request.question ? 83 : 214))
        }
        if expanded {
            return CGSize(width: max(Self.openSize.width, metrics.width + 400), height: Self.openSize.height + (showTip && !windowSnap.dragging ? Self.tipHeight : 0))
        }
        var h = metrics.height
        if showingMusicCard { h += 64 }
        else if showingSneak { h += 30 }
        else if lyricStrip != nil { h += 21 }
        // Tıklayınca-aç modunda üstüne gelince hafifçe büyüsün: tıklanabilir olduğunu belli etsin.
        let grow: CGFloat = hovering && !opensOnHover ? 6 : 0
        let width = metrics.width + leftSide + rightSide + 2 * radii().top + grow * 2
        return CGSize(width: width, height: h + grow)
    }

    func shapeSizeOpen() -> CGSize {
        CGSize(width: max(Self.openSize.width, metrics.width + 400) - 2 * 12, height: Self.openSize.height + (showTip ? Self.tipHeight : 0))
    }

    func radii() -> (top: CGFloat, bottom: CGFloat) {
        if claudePermissions.current != nil { return (12, 20) }
        if prompter.active { return (12, 20) }
        if expanded { return (12, 26) }
        if showingMusicCard { return (8, 16) }
        return (8, 10)
    }

    /// Animasyonu tetikleyen durum anahtarı.
    var modeKey: String {
        "\(prompter.active)-\(expanded)-\(hovering)-\(Int(store.settings.panelGenislik))-\(Int(store.settings.panelYukseklik))-\(activity)-\(privacyAlert)-\(tab)-\(showingSneak)-\(snapPermissionNotice)-\(showingMusicCard)-\(lyricStrip != nil)-\(clickOpened)-\(mirror.visible)-\(showTip)-\(windowSnap.dragging)-\(Int(leftSide))-\(Int(rightSide))-\(store.settings.cubbyYeriSabit)"
    }

    // MARK: Pencere

    func show() {
        let p = NotchPanel(
            contentRect: NSRect(origin: .zero, size: Self.windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.isMovable = false
        p.hidesOnDeactivate = false
        // giveBackKeyboard pencereyi bir an kapatıp açar; macOS'un kapanma efekti panelin hayaletini bırakıyordu.
        p.animationBehavior = .none
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.ignoresMouseEvents = true
        p.keyHandler = { [weak self] e in self?.handleKey(e) ?? false }
        p.keyEquivalentHandler = { [weak self] e in self?.clipboardKey(e) ?? false }

        p.permissionClickReady = { [weak self] in self?.claudePermissions.canClick(at: $0) ?? false }

        let host = ClaudePermissionHost(rootView: NotchRoot(c: self, p: prompter, store: store, voice: voice, claudePermissions: claudePermissions))
        host.sizingOptions = []
        p.contentView = host
        panel = p

        applySharing()
        position()
        if screen != nil { p.orderFrontRegardless() }

        privacy.startMuteWatch()
        applyWatches()
        installMouseMonitors()
        effects.start(in: self)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.screenChanged() }
            }
            .store(in: &bag)

        store.$settings
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.applySharing()
                        self?.prompter.configureView()
                        self?.applyWatches()
                    }
                }
            }
            .store(in: &bag)
    }

    private func updateWeather() {
        guard MusicDemo.active == nil else { return }
        weather.configure(useLocation: store.settings.konumdanHava, fix: location.usableFix, city: store.settings.sehir)
    }

    private func checkWeather() {
        guard MusicDemo.active == nil else { return }
        location.check()
        weather.refresh()
    }

    /// Ayarda kapalı olan hiç çalışmaz.
    private func applyWatches() {
        let s = store.settings
        clipboard.configure(s)
        agents.setEnabled(s.kapaliAjan)
        downloads.setEnabled(s.kapaliIndirme)
        downloads.steam.setEnabled(s.steamIndirme)
        effects.configure(in: self)
        if !s.radyo { radio.stop() }
        levels.setEnabled(s.sesParlaklik)
        privacy.configure(alerts: s.kapaliGizlilik, eyeBreaks: s.gozMolasi, meeting: s.gorusmedeDuraklat)
        configureWindowSnap(s.pencereHizala)
        guard s.gozMolasi != (eyeTimer != nil) else { return }
        eyeTimer?.invalidate()
        eyeTimer = nil
        eyeMinutes = 0
        guard s.gozMolasi else { return }
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.eyeTick() }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        eyeTimer = t
    }

    private func eyeTick() {
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        eyeMinutes = Self.eyeMinutes(eyeMinutes, idle: idle)
        guard eyeMinutes >= 20, !privacy.cameraOn, !prompter.active, !expanded else { return }
        eyeMinutes = 0
        flash(L("Göz molası: 20 saniye uzağa bak"), seconds: 20)
    }

    /// 5 dk dokunulmadıysa zaten dinlendi: baştan say. Kısa duraklama sayılır (okuyor olabilir).
    nonisolated static func eyeMinutes(_ m: Int, idle: Double) -> Int { idle >= 300 ? 0 : m + 1 }

    func plainPaste() {
        switch PlainPaste.run() {
        case .pasted: break
        case .onlyStripped: flash(L("Biçim silindi, ⌘V ile yapıştır"), seconds: 3)
        case .noText: flash(L("Panoda yazı yok"), seconds: 2)
        }
    }

    /// Seçilen bölge hazır: paneli aç, fare bir kez girip çıkınca kapanır.
    private func openForPick() {
        guard !prompter.active else { return }
        mirror.visible = false
        pinned = true
        autoPinned = true
        panel?.makeKey() // ekran dışı önizlemede panel yok
        mouseMoved()
    }

    func shelvePick(_ url: URL) {
        let to = FileActionRunner.target(url.deletingPathExtension().lastPathComponent, url.pathExtension)
        guard (try? FileManager.default.moveItem(at: url, to: to)) != nil else { return }
        picker.close(keepFile: true)
        shelf.add([to])
        tab = .raf
    }

    private func applySharing() {
        // Yalnız metin akarken gizlenir; yoksa kullanıcı Cubby'nin ekran görüntüsünü bile alamaz.
        panel?.sharingType = store.settings.paylasimdaGizle && prompter.active ? .none : .readOnly
    }

    private func position() {
        guard let screen else { return }
        let f = screen.frame
        let size = Self.windowSize
        panel.setFrame(NSRect(x: f.midX - size.width / 2, y: f.maxY - size.height, width: size.width, height: size.height), display: true)
    }

    func screenChanged() {
        screen = Self.pickScreen()
        guard let screen else {
            enterWork?.cancel(); enterWork = nil
            leaveWork?.cancel(); leaveWork = nil
            setHovering(false)
            panel.orderOut(nil)
            return
        }
        metrics = .of(screen)
        position()
        panel.orderFrontRegardless()
        mouseMoved(userMoved: false)
    }

    // MARK: Fare

    private func hitRect() -> CGRect {
        guard let screen else { return .null }
        let f = screen.frame
        let size = shapeSize()
        let r = ClosedNotchSides.frame(size: size, shift: closedShift, screen: f)
        // Çıkarken biraz pay bırak, kenarda titremesin.
        return hovering ? r.insetBy(dx: -12, dy: -12) : r.insetBy(dx: -2, dy: -2)
    }

    private var compactMusicHit: CGRect {
        guard showingClosedMusic, let frame = screen?.frame else { return .null }
        return CGRect(x: frame.midX - metrics.width / 2 - ClosedMusicLayout.trailing - ClosedMusicLayout.width,
                      y: frame.maxY - (metrics.height + ClosedMusicLayout.cover) / 2,
                      width: ClosedMusicLayout.width, height: ClosedMusicLayout.cover)
    }

    private func compactMusicEvent(_ event: NSEvent) -> Bool {
        guard let panel, event.window === panel else { return false }
        let point = panel.convertPoint(toScreen: event.locationInWindow)
        let hit = compactMusicHit
        let onCover = hit.contains(point) && point.x < hit.minX + ClosedMusicLayout.cover
        switch event.type {
        case .rightMouseDown where onCover:
            showMusicCard()
            return true
        case .leftMouseDown where hit.contains(point):
            musicPressPoint = point
            musicPressOpenedCard = false
            if onCover {
                let work = DispatchWorkItem { [weak self] in
                    guard let self, self.compactMusicHit.contains(NSEvent.mouseLocation) else { return }
                    self.musicPressOpenedCard = true
                    self.showMusicCard()
                }
                musicPressWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
            }
            return true
        case .leftMouseDragged where musicPressPoint != nil:
            if let start = musicPressPoint, hypot(point.x - start.x, point.y - start.y) > 5 {
                musicPressWork?.cancel()
            }
            return true
        case .leftMouseUp where musicPressPoint != nil:
            musicPressWork?.cancel()
            musicPressWork = nil
            musicPressPoint = nil
            if !musicPressOpenedCard, hit.contains(point) { openClosedMusicSource() }
            return true
        default: return false
        }
    }

    /// Sürüklenen şey dosya mı? (Bağlantı ya da yazı sürüklerken raf açılmasın.)
    private var dragCarriesFiles: Bool {
        let types = NSPasteboard(name: .drag).types ?? []
        return types.contains(.fileURL) || types.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType"))
    }

    private var snapNotch: CGRect {
        guard let screen else { return .null }
        let f = screen.frame
        return CGRect(x: f.midX - metrics.width / 2, y: f.maxY - metrics.height,
                      width: metrics.width, height: metrics.height).insetBy(dx: -2, dy: -2)
    }

    var snapTargetSize: CGSize {
        CGSize(width: max(Self.openSize.width, metrics.width + 400) - 2 * (12 + SnapLayout.inset),
               height: Self.openSize.height - metrics.height - 2 * SnapLayout.inset)
    }

    private var snapTargetRect: CGRect {
        guard let screen else { return .null }
        let size = snapTargetSize
        let top = screen.frame.maxY - metrics.height - SnapLayout.inset
        return CGRect(x: screen.frame.midX - size.width / 2, y: top - size.height,
                      width: size.width, height: size.height)
    }

    private func configureWindowSnap(_ enabled: Bool) {
        windowSnap.setDragEnabled(enabled)
        if !enabled {
            for monitor in snapMonitors { NSEvent.removeMonitor(monitor) }
            snapMonitors.removeAll()
            return
        }
        guard snapMonitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.snapMouse(event) }
        }) { snapMonitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.snapMouse(event) }
            return event
        }) { snapMonitors.append(monitor) }
    }

    private func snapMouse(_ event: NSEvent) {
        guard claudePermissions.current == nil || windowSnap.dragging else { return }
        let point: CGPoint
        if let eventPoint = event.cgEvent?.location, let primary = NSScreen.screens.first?.frame {
            point = SnapCoordinates.cocoaPoint(from: eventPoint, primary: primary)
        } else {
            point = NSEvent.mouseLocation
        }
        switch event.type {
        case .leftMouseDown:
            windowSnap.mouseDown(at: point)
        case .leftMouseDragged:
            guard !prompter.active,
                  windowSnap.dragging || snapNotch.insetBy(dx: -80, dy: -90).contains(point),
                  !dragCarriesFiles else { return }
            windowSnap.mouseDragged(to: point, notch: snapNotch, targets: snapTargetRect)
            if windowSnap.dragging {
                enterWork?.cancel(); enterWork = nil
                leaveWork?.cancel(); leaveWork = nil
                panel.ignoresMouseEvents = true
            }
        case .leftMouseUp:
            let wasDragging = windowSnap.dragging
            windowSnap.mouseUp(at: point, targets: snapTargetRect, screen: screen,
                               canSnap: !prompter.active && !dragCarriesFiles)
            if wasDragging { mouseMoved() }
        default: break
        }
    }

    private func installMouseMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseMoved(userInput: true) }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            MainActor.assumeIsolated { self?.mouseMoved(userInput: true) }
            return e
        }) { monitors.append(l) }
        if let d = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown], handler: { [weak self] e in
            let handled = MainActor.assumeIsolated {
                guard let self else { return false }
                if self.compactMusicEvent(e) { return true }
                if e.type == .leftMouseDown { self.mouseDown() }
                return false
            }
            return handled ? nil : e
        }) { monitors.append(d) }
        // İki parmakla yatay kaydırma: sonraki / önceki şarkı.
        if let w = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel], handler: { [weak self] e in
            MainActor.assumeIsolated { self?.scrolled(e) ?? false } ? nil : e
        }) { monitors.append(w) }
    }

    private func mouseDown() {
        guard claudePermissions.current == nil else { return }
        guard hovering, !opensOnHover, !clickOpened, !prompter.active else { return }
        clickOpened = true
        mouseMoved()
    }

    /// Kaydırmayı yuttuysa `true`.
    private func scrolled(_ e: NSEvent) -> Bool {
        guard claudePermissions.current == nil else { return false }
        guard hovering || compactMusicHit.contains(NSEvent.mouseLocation),
              !prompter.active, media.track != nil else { return false }
        // Açık panelde yalnız Ana sekmede; liste kaydırmasını bozmasın.
        guard !expanded || tab == .ana else { return false }
        guard abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) * 1.5 else { return false }
        if e.phase == .began { swipeAcc = 0 }
        swipeAcc += e.scrollingDeltaX
        if abs(swipeAcc) > 60, Date().timeIntervalSince(lastSwipe) > 0.6 {
            // Doğal kaydırma: parmaklar sola → sonraki.
            if swipeAcc < 0 { media.next() } else { media.previous() }
            swipeAcc = 0
            lastSwipe = Date()
        }
        return true
    }

    private func mouseMoved(userMoved: Bool = true, userInput: Bool = false) {
        if userInput { effects.activity(in: self) }
        let point = NSEvent.mouseLocation
        expireMusicIfNeeded(at: point)
        let now = ProcessInfo.processInfo.systemUptime
        if screen != nil, panel?.isVisible == true, now - lastGazeUpdate >= 1.0 / 30,
           introCubbyVisible || expanded || catVisible {
            lastGazeUpdate = now
            NotificationCenter.default.post(name: CubbyLiveView.mouseMoved, object: nil)
        }
        if claudePermissions.current != nil {
            guard let frame = screen?.frame else { return }
            let size = shapeSize()
            let card = CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height, width: size.width, height: size.height)
            panel?.ignoresMouseEvents = !card.contains(point)
            return
        }
        if userMoved, away { away = false }
        guard let screen, panel != nil, !windowSnap.dragging else { return }
        let hit = hitRect()
        let card = ClosedNotchSides.frame(size: shapeSize(), shift: closedShift, screen: screen.frame)
        let belowBar = point.y < screen.frame.maxY - metrics.height
        let onMusicCard = showingMusicCard && belowBar && card.contains(point)
        if musicCardHovered != onMusicCard {
            musicCardHovered = onMusicCard
            if onMusicCard { musicCardWork?.cancel(); musicCardWork = nil }
            else { dismissMusicCard(after: 1.5) }
        }
        let onCompactMusic = compactMusicHit.contains(point)
            && (NSEvent.pressedMouseButtons & 1 == 0 || musicPressPoint != nil || !dragCarriesFiles)
        let hiddenScore = store.settings.skorGizle && !expanded && activity == .match
        if hiddenScore || snapPermissionNotice {
            let reveal = hiddenScore && card.contains(point) && !belowBar && !snapNotch.contains(point)
            if reveal != scoreHovered { scoreHovered = reveal }
        } else if scoreHovered {
            scoreHovered = false
        }
        if onMusicCard || onCompactMusic || (snapPermissionNotice && !expanded && !prompter.active && card.contains(point)) {
            enterWork?.cancel()
            enterWork = nil
            panel.ignoresMouseEvents = false
            return
        }
        // Menü çubuğunda müzik yuvanın dışındaki alanı ve menü simgelerini kapatmasın.
        let limitToNotch = (hiddenScore && !hovering && !pinned) ||
            ((showingClosedMusic || showingMusicCard) && !belowBar)
        var inside = (limitToNotch ? snapNotch : hit).contains(point)
        if clipboardWaitForMouseExit {
            if !inside { clipboardWaitForMouseExit = false }
            else { inside = false }
        }
        // Fare basılıyken (sürükleme) yalnız dosya taşınıyorsa aç.
        if inside, !hovering, NSEvent.pressedMouseButtons & 1 != 0, !dragCarriesFiles { inside = false }
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }

        if inside {
            leaveWork?.cancel(); leaveWork = nil
            if !hovering && enterWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated {
                        self?.enterWork = nil
                        self?.setHovering(true)
                    }
                }
                enterWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + (NSEvent.pressedMouseButtons & 1 != 0 ? 0.05 : 0.14), execute: w)
            }
        } else {
            enterWork?.cancel(); enterWork = nil
            if hovering && leaveWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated {
                        self?.leaveWork = nil
                        self?.setHovering(false)
                    }
                }
                leaveWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: w)
            }
        }
    }

    private func setHovering(_ on: Bool) {
        guard hovering != on else { return }
        if on, showingMusicCard { hideMusicCard() }
        hovering = on
        prompter.hoverPaused = on
        if on { clipboard.checkNow() } else { forgetPick(); forgetOverlays(); agents.markSeen() }
        // Dosya sürüklerken gelindiyse tıklama beklemeden aç (rafa bırakabilsin).
        if on, NSEvent.pressedMouseButtons & 1 != 0 { clickOpened = true }
        if on {
            // Ok tuşları çalışsın diye teleprompter sırasında klavyeyi al.
            if prompter.active { panel.makeKey() }
        } else {
            clickOpened = false
            if autoPinned && !clipboardKeyboardOpen {
                autoPinned = false
                pinned = false
            }
            if !pinned {
                giveBackKeyboard()
                mirror.visible = false
            }
        }
        // Boyut değişti, fare alanını yeniden hesapla.
        mouseMoved()
    }

    func permissionCardChanged() {
        panel.permissionCard = claudePermissions.current?.id
        if panel.permissionCard != nil {
            enterWork?.cancel(); enterWork = nil
            leaveWork?.cancel(); leaveWork = nil
            giveBackKeyboard()
        }
        objectWillChange.send()
        mouseMoved(userMoved: false)
    }

    /// Ayarlar ya da tanıtım açık kaldıysa: bir dakika dönülmezse panel normale döner.
    private func forgetOverlays() {
        guard settingsOpen || pickIntro else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.expanded else { return }
                self.settingsOpen = false
                self.pickIntro = false
            }
        }
    }

    func openSettings() {
        guard !prompter.active else { return }
        closeOverlays()
        settingsOpen = true
        if !expanded { pinned = true; autoPinned = true }
        panel.makeKey()
        mouseMoved()
    }

    func prepareForIntro() {
        guard settingsOpen else { return }
        settingsOpen = false
        if autoPinned {
            autoPinned = false
            setPinned(false)
        }
    }

    func setIntroHover(_ enabled: Bool) {
        guard introHover != enabled else { return }
        introHover = enabled
        objectWillChange.send()
        mouseMoved(userMoved: false)
    }

    /// İlk basışta ne yaptığını anlatır, sonrakilerde doğrudan başlar.
    func grabText() {
        if UserDefaults.standard.bool(forKey: "secimTanitildi") { setPinned(false); picker.start(); return }
        closeOverlays()
        pickIntro = true
    }

    func startFirstGrab() {
        UserDefaults.standard.set(true, forKey: "secimTanitildi")
        pickIntro = false
        setPinned(false)
        picker.start()
    }

    /// Yanlışlıkla çıkınca seçim kaybolmasın; bir dakika dönülmezse silinir.
    private func forgetPick() {
        guard let url = picker.pick?.url else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.expanded, self.picker.pick?.url == url else { return }
                self.picker.close()
            }
        }
    }

    /// Panel klavyeyi tuttuysa öndeki uygulamaya geri ver.
    func giveBackKeyboard() {
        guard screen != nil, panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    // MARK: Klavye

    func dismissClipboardPanel() {
        clipboardKeyboardOpen = false
        pinned = false
        autoPinned = false
        clickOpened = false
        closeOverlays()
        clipboardWaitForMouseExit = true
        enterWork?.cancel()
        enterWork = nil
        setHovering(false)
        giveBackKeyboard()
        mouseMoved()
    }

    private func handleKey(_ e: NSEvent) -> Bool {
        if clipboardKey(e) { return true }
        guard prompter.active else {
            if e.keyCode == 53 { // Esc
                pinned = false
                autoPinned = false
                closeOverlays()
                giveBackKeyboard()
                return true
            }
            return false
        }
        switch e.keyCode {
        case 126: prompter.nudge(-1); return true          // ↑
        case 125: prompter.nudge(1); return true           // ↓
        case 123: prompter.changeSpeed(-6); return true    // ←
        case 124: prompter.changeSpeed(6); return true     // →
        case 49: prompter.togglePause(); return true       // boşluk
        case 53: stopPrompter(); return true               // Esc
        default: return false
        }
    }

    // MARK: Teleprompter

    func startSelected() {
        guard let s = store.selected,
              !s.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.saveNow()
        if clipboardKeyboardOpen {
            clipboardKeyboardOpen = false
            clipboardKeyboard.cancel()
        }
        pinned = false
        giveBackKeyboard()
        prompter.start(s)
        applySharing()
        restartVoice()
        mouseMoved()
    }

    func stopPrompter() {
        prompter.stop()
        applySharing()
        voice.stop()
        giveBackKeyboard()
        mouseMoved()
    }

    func togglePrompter() {
        if prompter.active { prompter.togglePause() } else { startSelected() }
    }

    func restartVoice() {
        guard prompter.active else { voice.stop(); return }
        let s = store.settings
        voice.start(glow: s.sesParilti, follow: prompter.following, locale: prompter.speechLocale, hints: prompter.hintWords)
    }

    /// Kısayolla belli bir sekmeyi aç (ör. ⌃⌥V → pano).
    func openPanel(_ t: PanelTab, toggle: Bool = true, takeKeyboard: Bool = true) {
        guard !prompter.active else { return }
        if clipboardKeyboardOpen {
            clipboardKeyboardOpen = false
            clipboardKeyboard.cancel()
        }
        if toggle && pinned && autoPinned && tab == t {
            autoPinned = false
            setPinned(false)
            return
        }
        closeOverlays()
        tab = t
        pinned = true
        autoPinned = true
        if takeKeyboard { panel.makeKey() }
        mouseMoved()
    }

    func dismissIntroClipboard() {
        guard autoPinned, tab == .pano, !overlayOpen, !clipboardKeyboardOpen else { return }
        autoPinned = false
        setPinned(false)
    }

    func quickCapture() {
        guard store.settings.cubbyyeSoyle, !prompter.active else { return }
        openPanel(.ajanda, toggle: false)
        captureRequest += 1
    }

    func setPinned(_ on: Bool) {
        if !on, clipboardKeyboardOpen {
            closeClipboard()
            return
        }
        pinned = on
        if !on && !hovering {
            giveBackKeyboard()
            mirror.visible = false
        }
        mouseMoved()
    }
}
