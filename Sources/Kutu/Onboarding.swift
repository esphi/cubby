import AppKit
import Carbon
import Combine
import SwiftUI

@MainActor
final class OnboardingSession {
    private let c: NotchController
    private let finish: () -> Void
    private var flow: OnboardingFlow
    private let scene = OnboardingSceneState()
    private let coach = OnboardingPanel()
    private let host = NSHostingView(rootView: AnyView(EmptyView()))
    private var shades: [NSPanel] = []
    private var screen: NSScreen?
    private var observers = Set<AnyCancellable>()
    private var practice: AnyCancellable?
    private var transition: Task<Void, Never>?
    private var keyMonitors: [Any] = []
    private var showedClipboard = false
    private var cardSize = CGSize.zero
    private static let escapeID: UInt32 = 100

    init(controller: NotchController, startAt: OnboardingFlow.Step?, finish: @escaping () -> Void) {
        c = controller
        flow = OnboardingFlow(startAt: startAt)
        self.finish = finish
        coach.level = .init(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        coach.becomesKeyOnlyIfNeeded = false
        coach.contentView = host
    }

    func start() {
        c.prepareForIntro()
        installEscape()
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.arrangeScreens() }
            .store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, screen != c.screen else { return }
                arrangeScreens()
            }
            .store(in: &observers)
        Publishers.Merge(c.objectWillChange, c.prompter.objectWillChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.positionCoach() }
            .store(in: &observers)
        updateStage()
        arrangeScreens()
    }

    func bringForward() {
        for shade in shades { shade.orderFrontRegardless() }
        if screen != nil { coach.orderFrontRegardless() }
    }

    private func arrangeScreens() {
        let target = c.screen
        screen = target
        for shade in shades { shade.orderOut(nil) }
        shades = NSScreen.screens.map { display in
            let shade = OnboardingPanel()
            shade.level = .init(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
            shade.ignoresMouseEvents = true
            if display == target {
                shade.contentView = NSHostingView(rootView: OnboardingScene(
                    scene: scene, metrics: .of(display), look: c.catLook, confetti: c.store.settings.konfeti,
                    width: display.frame.width, height: display.frame.height))
            } else {
                shade.backgroundColor = NSColor.black.withAlphaComponent(0.55)
            }
            shade.setFrame(display.frame, display: false)
            return shade
        }
        positionCoach()
        if target == nil { coach.orderOut(nil) }
        bringForward()
    }

    private func positionCoach() {
        guard let screen, flow.stage != .finished else { return }
        let frame = screen.frame
        let sceneHeight: CGFloat
        switch flow.stage {
        case .opening, .celebration: sceneHeight = c.metrics.height + 184
        default: sceneHeight = c.metrics.height + 22
        }
        // Panel açıkken kart altına kayar. Çentik penceresi her zaman üst seviyededir.
        let top = frame.maxY - max(sceneHeight, c.shapeSize().height + 12)
        let rect = CGRect(x: frame.midX - cardSize.width / 2,
                          y: max(frame.minY + 8, top - cardSize.height),
                          width: cardSize.width, height: cardSize.height)
        if coach.frame != rect { coach.setFrame(rect, display: true) }
    }

    private func installEscape() {
        // Dosya ve yazı başka uygulamalardan gelirken de Esc çalışabilsin.
        let status = HotKeys.register(id: Self.escapeID, keyCode: kVK_Escape, modifiers: 0) { [weak self] in
            self?.handle(.close)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == kVK_Escape, let self else { return event }
            self.handle(.close)
            return nil
        }) { keyMonitors.append(local) }
        if status != noErr,
           let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
               if event.keyCode == kVK_Escape { self?.handle(.close) }
           }) { keyMonitors.append(global) }
    }

    private func handle(_ event: OnboardingFlow.Event) {
        let previous = flow.stage
        flow.handle(event)
        guard previous != flow.stage else { return }

        if case .coaching(.clipboard, true) = previous, showedClipboard {
            showedClipboard = false
            c.dismissIntroClipboard()
        }

        if flow.stage == .finished {
            transition?.cancel()
            transition = nil
            practice = nil
            observers.removeAll()
            for monitor in keyMonitors { NSEvent.removeMonitor(monitor) }
            keyMonitors.removeAll()
            HotKeys.unregister(id: Self.escapeID)
            c.setIntroHover(false)
            c.introCubbyVisible = false
            coach.orderOut(nil)
            coach.contentView = nil
            for shade in shades { shade.orderOut(nil) }
            shades.removeAll()
            UserDefaults.standard.set(true, forKey: "kurulumBitti")
            finish()
            return
        }

        if flow.stage == .coaching(.clipboard, confirmed: true), !c.prompter.active, c.claudePermissions.current == nil {
            showedClipboard = !c.pinned
            c.openPanel(.pano, toggle: false, takeKeyboard: false)
        }
        updateStage()
    }

    private func updateStage() {
        transition?.cancel()
        transition = nil
        practice = nil
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        c.setIntroHover(flow.stage == .coaching(.hover, confirmed: false) || flow.stage == .coaching(.hover, confirmed: true))
        c.introCubbyVisible = flow.stage == .opening || flow.stage == .celebration
        scene.stage = flow.stage

        switch flow.stage {
        case .opening:
            if reduceMotion { handle(.openingEnded); return }
            transition = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(30))
                guard !Task.isCancelled, let self else { return }
                withAnimation(.spring(response: 0.76, dampingFraction: 0.79)) { self.scene.arrived = true }
                try? await Task.sleep(for: .milliseconds(440))
                guard !Task.isCancelled else { return }
                scene.wave = UUID()
                try? await Task.sleep(for: .milliseconds(2530))
                guard !Task.isCancelled else { return }
                handle(.openingEnded)
            }
        case .coaching(let step, let confirmed):
            if confirmed { after(.milliseconds(800), send: .feedbackEnded) }
            else { watch(step) }
        case .celebration:
            if reduceMotion { handle(.celebrationEnded); return }
            after(.milliseconds(1400), send: .celebrationEnded)
        case .finished:
            return
        }

        host.rootView = AnyView(OnboardingCoach(stage: flow.stage, store: c.store, agenda: c.agenda,
                                               location: c.location, focus: c.focus, send: { [weak self] in self?.handle($0) }))
        cardSize = host.fittingSize
        positionCoach()
    }

    private func after(_ duration: Duration, send event: OnboardingFlow.Event) {
        transition = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.handle(event)
        }
    }

    private func watch(_ step: OnboardingFlow.Step) {
        switch step {
        case .hover:
            practice = Publishers.Merge(c.objectWillChange, c.prompter.objectWillChange)
                .receive(on: DispatchQueue.main)
                .map { [weak c] in c?.expanded == true }
                .prepend(c.expanded)
                .removeDuplicates()
                .filter { $0 }
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.handle(.panelOpened) }
        case .shelf:
            practice = c.shelf.$items.map(\.count)
                .scan((count: c.shelf.items.count, grew: false)) { previous, count in (count, count > previous.count) }
                .filter(\.grew)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.handle(.fileAdded) }
        case .clipboard:
            c.clipboard.checkNow()
            let existingIDs = Set(c.clipboard.entries.lazy.filter { !$0.isImage }.map(\.id))
            practice = c.clipboard.$entries
                .map { Set($0.lazy.filter { !$0.isImage }.map(\.id)) }
                .scan((ids: existingIDs, addedText: false)) { previous, ids in (ids, !ids.isSubset(of: previous.ids)) }
                .filter(\.addedText)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.handle(.textCopied) }
        case .activity:
            practice = c.focus.$running.dropFirst()
                .filter { $0 }
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.handle(.focusStarted) }
        default:
            break
        }
    }
}

private final class OnboardingPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { !ignoresMouseEvents }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class OnboardingSceneState: ObservableObject {
    @Published var stage = OnboardingFlow.Stage.opening
    @Published var arrived = false
    @Published var wave: UUID?
}

private struct OnboardingScene: View {
    @ObservedObject var scene: OnboardingSceneState
    let metrics: NotchMetrics
    let look: CubbyLook
    let confetti: Bool
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.55)
            switch scene.stage {
            case .opening:
                VStack(spacing: 12) {
                    cubby(.init(mood: .peek, outfit: look.outfit, skin: look.skin), wave: scene.wave)
                        .offset(y: scene.arrived ? 0 : -126)
                        .opacity(scene.arrived ? 1 : 0)
                    Text(L("Merhaba, ben Cubby."))
                        .opacity(scene.arrived ? 1 : 0)
                }
                .padding(.top, 21)
                .frame(width: width, height: 176, alignment: .top)
                .clipped()
                .padding(.top, metrics.height)
            case .coaching(let step, let confirmed) where [.hover, .shelf, .activity].contains(step):
                let color = confirmed ? Color(hex: "#88E6AB") : Color(hex: "#BFC5FF")
                // Üst kenarı ekranın dışında bırakarak gerçek ya da sahte çentiği alttan sar.
                UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14)
                    .strokeBorder(color.opacity(0.9), lineWidth: 1)
                    .shadow(color: color, radius: 5)
                    .frame(width: metrics.width + 16, height: metrics.height + 7)
                    .offset(y: -2)
            case .coaching(.clipboard, _):
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(hex: "#BFC5FF"))
                    .shadow(color: Color(hex: "#BFC5FF"), radius: 4)
                    .padding(.top, metrics.height + 5)
            case .celebration:
                if confetti, NotchEffects.allowsParticles {
                    NotchConfetti().frame(width: 290, height: 175)
                        .padding(.top, metrics.height)
                }
                VStack(spacing: 12) {
                    cubby(.init(mood: .happy, outfit: look.outfit, skin: look.skin), awake: true)
                    Text(L("Hazırsın"))
                }
                .padding(.top, metrics.height + 21)
            default:
                EmptyView()
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .font(.system(size: 24, weight: .semibold))
        .foregroundStyle(.white)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func cubby(_ look: CubbyLook, awake: Bool = false, wave: UUID? = nil) -> some View {
        CubbyLive(look: look, awake: awake, wave: wave)
            .frame(width: 98 * CubbyLive.aspect, height: 98)
    }
}
