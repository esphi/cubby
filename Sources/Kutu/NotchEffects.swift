import AppKit
import Combine
import SwiftUI

@MainActor
final class NotchEffects: ObservableObject {
    struct Greeting: Identifiable {
        let id = UUID()
        let text: String
    }

    @Published private(set) var confetti: UUID?
    @Published private(set) var greeting: Greeting?

    private var pendingConfetti = false
    private var pendingGreeting: String?
    private var readyGames: [String] = []
    private var confettiEnd: Task<Void, Never>?
    private var greetingEnd: Task<Void, Never>?
    private var activityMonitors: [Any] = []
    private var workspaceEvents = Set<AnyCancellable>()
    private var lastInput: Date?
    private var inactiveSince: Date?
    private let greetingDayKey = "cubbySonSelamGunu"
    private let departureKey = "cubbySonAyrilis"

    static var allowsParticles: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    func start(in controller: NotchController) {
        controller.downloads.steam.onDone = { [weak controller] name in
            if let controller { controller.effects.gameReady(name, in: controller) }
        }
        controller.agenda.onLastTodayDone = { [weak controller] in
            if let controller { controller.effects.celebrate(in: controller) }
        }
        controller.focus.$completedToday.dropFirst().sink { [weak controller] _ in
            if let controller { controller.effects.celebrate(in: controller) }
        }.store(in: &workspaceEvents)
        observeSession()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, .NSProcessInfoPowerStateDidChange] {
            let center = name == .NSProcessInfoPowerStateDidChange ? NotificationCenter.default : workspace
            center.publisher(for: name).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    if !Self.allowsParticles { self?.cancelConfetti() }
                }.store(in: &workspaceEvents)
        }
        activity(in: controller, opening: true)
    }

    func configure(in controller: NotchController) {
        let settings = controller.store.settings
        if !settings.konfeti { cancelConfetti() }
        let enabled = settings.selam && settings.kedi
        if !enabled {
            for monitor in activityMonitors { NSEvent.removeMonitor(monitor) }
            activityMonitors.removeAll()
            lastInput = nil
            inactiveSince = nil
            pendingGreeting = nil
            if greeting != nil { greeting = nil }
            return
        }
        guard activityMonitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak controller] _ in
            MainActor.assumeIsolated {
                if let controller { controller.effects.activity(in: controller) }
            }
        }) { activityMonitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak controller] event in
            MainActor.assumeIsolated {
                if let controller { controller.effects.activity(in: controller) }
            }
            return event
        }) { activityMonitors.append(monitor) }
    }

    private func observeSession() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification] {
            center.publisher(for: name).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self, self.lastInput != nil, self.inactiveSince == nil else { return }
                    self.inactiveSince = Date()
                }.store(in: &workspaceEvents)
        }
        // Uyanmak tek başına giriş sayılmaz. Selam ilk kullanıcı girdisinde gösterilir.
        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in
                guard let self, let last = self.lastInput else { return }
                UserDefaults.standard.set(last, forKey: self.departureKey)
            }.store(in: &workspaceEvents)
    }

    func activity(in controller: NotchController, opening: Bool = false) {
        guard controller.store.settings.selam, controller.catOn else { return }
        let now = Date()
        let defaults = UserDefaults.standard
        let prior = lastInput ?? (defaults.object(forKey: departureKey) as? Date)
        lastInput = now
        let lastPresent = min(prior ?? now, inactiveSince ?? now)
        inactiveSince = nil
        if opening {
            let day = Calendar.current.startOfDay(for: now)
            if (defaults.object(forKey: greetingDayKey) as? Date) != day {
                defaults.set(day, forKey: greetingDayKey)
                pendingGreeting = L("Günaydın")
                showPending(in: controller)
                return
            }
        }
        guard now.timeIntervalSince(lastPresent) > 4 * 60 * 60 else { return }
        pendingGreeting = L("Tekrar hoş geldin")
        showPending(in: controller)
    }

    func celebrate(in controller: NotchController) {
        guard controller.store.settings.konfeti, Self.allowsParticles else { return }
        pendingConfetti = true
        showPending(in: controller)
    }

    func gameReady(_ name: String, in controller: NotchController) {
        readyGames.append(name)
        if controller.store.settings.konfeti, Self.allowsParticles { pendingConfetti = true }
        showPending(in: controller)
    }

    func showPending(in controller: NotchController) {
        guard controller.effectsCanShow else { return }
        if !readyGames.isEmpty {
            controller.flash(L("%@ hazır", readyGames.joined(separator: ", ")), seconds: 4)
            readyGames.removeAll()
        }
        if let text = pendingGreeting {
            pendingGreeting = nil
            greeting = Greeting(text: text)
            greetingEnd?.cancel()
            greetingEnd = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { self?.greeting = nil }
            }
        }
        if pendingConfetti {
            pendingConfetti = false
            guard Self.allowsParticles, controller.store.settings.konfeti else { return }
            confetti = UUID()
            confettiEnd?.cancel()
            confettiEnd = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled { self?.confetti = nil }
            }
        }
    }

    private func cancelConfetti() {
        pendingConfetti = false
        confettiEnd?.cancel()
        if confetti != nil { confetti = nil }
    }

    deinit {
        confettiEnd?.cancel()
        greetingEnd?.cancel()
        for monitor in activityMonitors { NSEvent.removeMonitor(monitor) }
    }
}

extension NotchController {
    var effectsCanShow: Bool { !expanded && !hovering && !prompter.active }
    var cubbyStaysOnRight: Bool { store.settings.cubbyYeriSabit || effects.greeting != nil }
}

struct NotchConfetti: NSViewRepresentable {
    func makeNSView(context: Context) -> ConfettiEmitterView { ConfettiEmitterView() }
    func updateNSView(_ view: ConfettiEmitterView, context: Context) {}
}

final class ConfettiEmitterView: NSView {
    private let emitter = CAEmitterLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(emitter)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: 100, height: 0)
        emitter.seed = UInt32.random(in: .min ... .max)
        emitter.emitterCells = [NSColor.systemPink, .systemYellow, .systemTeal, .systemPurple, .systemGreen].map { color in
            let cell = CAEmitterCell()
            cell.contents = Self.particle
            cell.color = color.cgColor
            cell.birthRate = 32
            cell.lifetime = 1.06
            cell.lifetimeRange = 0.18
            cell.velocity = 62
            cell.velocityRange = 26
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = 1.35
            cell.yAcceleration = -132
            cell.spin = 2
            cell.spinRange = 5
            cell.alphaSpeed = -0.65
            return cell
        }
        let burst = CAKeyframeAnimation(keyPath: "birthRate")
        burst.values = [1, 1, 0]
        burst.keyTimes = [0, 0.65, 1]
        burst.duration = 0.27
        emitter.beginTime = CACurrentMediaTime()
        emitter.birthRate = 0
        emitter.add(burst, forKey: "konfeti")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY - 2)
        CATransaction.commit()
    }

    private static let particle: CGImage? = {
        let space = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil, width: 7, height: 4, bitsPerComponent: 8,
                                bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(CGColor(gray: 1, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: 7, height: 4))
        return context?.makeImage()
    }()
}

func cubbyWave() -> CAKeyframeAnimation {
    let wave = CAKeyframeAnimation(keyPath: "transform.rotation.z")
    wave.values = [0, 0.14, -0.07, 0.16, -0.07, 0.13, 0, 0.12, -0.04, 0]
    wave.keyTimes = [0, 0.08, 0.17, 0.26, 0.35, 0.44, 0.56, 0.71, 0.85, 1]
    wave.duration = 3
    wave.isAdditive = true
    wave.calculationMode = .cubic
    return wave
}
