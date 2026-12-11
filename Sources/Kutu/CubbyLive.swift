import AppKit
import SwiftUI

/// Çentikte yaşayan Cubby: gövde resim, gözler ayrı katman. Gözler fareyi izler, kırpar, kapanır.
/// Nefes ve göz kırpma ekran sunucusunda döner; uygulama yalnız göz bebeği kayınca iş yapar.
struct CubbyLive: NSViewRepresentable {
    static let aspect: CGFloat = 353.0 / 227.0
    let look: CubbyLook
    /// Panel açılınca bir kez zıplar.
    let awake: Bool

    var animated = true
    var wave: UUID? = nil

    func makeNSView(context: Context) -> CubbyLiveView { CubbyLiveView(animated: animated) }

    func updateNSView(_ v: CubbyLiveView, context: Context) {
        v.look = look
        v.greeted = awake
        v.wave = wave
    }
}

final class CubbyLiveView: NSView {
    private let animated: Bool
    private let figure = CALayer()
    private let body = CALayer()
    private let eyes = [CALayer(), CALayer()]
    private let pupils = [CALayer(), CALayer()]
    private let glints = [CALayer(), CALayer()]
    private let lids = [CAShapeLayer(), CAShapeLayer()]
    private let glasses = CAShapeLayer()
    private var observers: [NSObjectProtocol] = []
    private var gaze = CGPoint.zero
    private var items: [CubbyItem: CALayer] = [:]

    var look = CubbyLook(mood: .idle) {
        didSet {
            guard look != oldValue else { return }
            if look.skin != oldValue.skin { updateSkin(animated: canAnimate && window != nil) }
            if look.items != oldValue.items { dress() }
            if look.mood != oldValue.mood || look.items != oldValue.items { apply() }
        }
    }
    private var mood: MascotMood { look.mood }
    var greeted = false { didSet { if greeted, !oldValue { hop() } } }

    var wave: UUID? {
        didSet {
            guard oldValue != wave else { return }
            figure.removeAnimation(forKey: "selam")
            if wave != nil, canAnimate { figure.add(cubbyWave(), forKey: "selam") }
        }
    }

    static let mouseMoved = Notification.Name("CubbyMouseMoved")

    init(frame: NSRect = .zero, animated: Bool = true) {
        self.animated = animated
        super.init(frame: frame)
        wantsLayer = true
        layer = CALayer()
        figure.anchorPoint = CGPoint(x: 0.5, y: 0)
        layer?.addSublayer(figure)
        body.contentsGravity = .resizeAspect
        body.minificationFilter = .trilinear
        figure.addSublayer(body)
        for i in 0..<2 {
            eyes[i].backgroundColor = .white
            eyes[i].masksToBounds = true
            pupils[i].backgroundColor = CGColor(red: 0.05, green: 0.03, blue: 0.12, alpha: 1)
            glints[i].backgroundColor = .white
            pupils[i].addSublayer(glints[i])
            eyes[i].addSublayer(pupils[i])
            figure.addSublayer(eyes[i])
            lids[i].fillColor = nil
            lids[i].lineCap = .round
            figure.addSublayer(lids[i])
        }
        glasses.fillColor = nil
        glasses.strokeColor = CGColor(red: 1, green: 0.8, blue: 0.45, alpha: 1)
        figure.addSublayer(glasses)
        (eyes + lids + [glasses]).forEach { $0.zPosition = 2 }
        updateSkin(animated: false)

        let nc = NotificationCenter.default
        guard animated else { return }
        observers.append(nc.addObserver(forName: Self.mouseMoved, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.followMouse() }
        })
        observers.append(nc.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        })
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        })
        apply()
    }

    private var canAnimate: Bool {
        animated && !ProcessInfo.processInfo.isLowPowerModeEnabled && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Pencereden çıkan katmanın döngüleri düşer; geri gelince yeniden kur.
        if animated { apply() }
    }

    /// Gövdenin yeri: şapka ya da eldeki eşya sığsın diye gerektiği kadar küçülür, alta oturur.
    private var bodyRect: CGRect { look.bodyRect(in: bounds) }

    private var eyeRadius: CGFloat { bodyRect.height * 0.2 }

    private func updateSkin(animated: Bool) {
        let skin = look.skin
        let image = CubbySkins.image(for: skin)
        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           !ProcessInfo.processInfo.isLowPowerModeEnabled {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            body.add(fade, forKey: "renk")
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body.contents = image ?? CubbySkins.image(for: .mor)
        let darkLids = image != nil && [.beyaz, .buz, .krom, .sari].contains(skin)
        let stroke: CGColor = darkLids ? CGColor(red: 26.0 / 255, green: 16.0 / 255, blue: 48.0 / 255, alpha: 1) : .white
        lids.forEach { $0.strokeColor = stroke }
        CATransaction.commit()
    }

    /// Yeni eşya küçükten büyüyerek gelir, bırakılan hemen gider.
    private func dress() {
        for (i, l) in items where !look.items.contains(i) {
            l.removeFromSuperlayer()
            items[i] = nil
        }
        for i in look.items where items[i] == nil {
            let l = CALayer()
            l.contentsGravity = .resizeAspect
            l.minificationFilter = .trilinear
            l.contents = CubbyItems.image(i)
            l.opacity = i.opacity
            l.zPosition = i.behindEyes ? 1 : (i.slot == .neck ? 1.5 : 3)
            figure.addSublayer(l)
            items[i] = l
            guard canAnimate, window != nil else { continue }
            let pop = CASpringAnimation(keyPath: "transform.scale")
            pop.fromValue = 0.2
            pop.toValue = 1
            pop.damping = 11
            pop.stiffness = 220
            pop.duration = min(0.9, pop.settlingDuration)
            l.add(pop, forKey: "gel")
        }
        layout()
    }

    override func layout() {
        super.layout()
        let b = bodyRect, w = b.width, h = b.height, r = eyeRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        figure.bounds = bounds
        figure.position = CGPoint(x: bounds.midX, y: 0)
        body.frame = b
        for (i, l) in items {
            let p = i.place, iw = w * p.width
            l.bounds = CGRect(x: 0, y: 0, width: iw, height: iw * CubbyItems.ratio(i))
            l.position = CGPoint(x: b.minX + w * p.x, y: h * p.y)
            l.setValue(p.angle * .pi / 180, forKeyPath: "transform.rotation.z")
        }
        let ring = CGMutablePath()
        for i in 0..<2 {
            let c = CGPoint(x: b.minX + w * (i == 0 ? 0.345 : 0.625), y: h * 0.52)
            eyes[i].bounds = CGRect(x: 0, y: 0, width: 2 * r, height: 2 * r)
            eyes[i].position = c
            eyes[i].cornerRadius = r
            let p = r * 0.62
            pupils[i].bounds = CGRect(x: 0, y: 0, width: 2 * p, height: 2 * p)
            pupils[i].cornerRadius = p
            glints[i].frame = CGRect(x: p * 1.05, y: p * 1.05, width: p * 0.6, height: p * 0.6)
            glints[i].cornerRadius = p * 0.3
            lids[i].position = c
            lids[i].lineWidth = max(1.6, h * 0.075)
            ring.addEllipse(in: CGRect(x: c.x - r * 1.12, y: c.y - r * 1.12, width: r * 2.24, height: r * 2.24))
        }
        glasses.path = ring
        glasses.lineWidth = max(1.2, h * 0.05)
        CATransaction.commit()
        drawLids()
        placePupils(animated: false)
    }

    /// Kapalı göz: uykuda aşağı, sevinçte ve müzikte yukarı kavis.
    private func drawLids() {
        let r = eyeRadius * 0.72, k = mood == .sleep ? -r : r
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -r, y: -k * 0.3))
        p.addQuadCurve(to: CGPoint(x: r, y: -k * 0.3), control: CGPoint(x: 0, y: k * 1.1))
        lids.forEach { $0.path = p }
    }

    private func apply() {
        let closed = mood == .sleep || mood == .happy || mood == .music
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        eyes.forEach { $0.isHidden = closed }
        lids.forEach { $0.isHidden = !closed }
        glasses.isHidden = mood != .focus
        CATransaction.commit()
        drawLids()
        followMouse()

        for key in figure.animationKeys() ?? [] where key != "selam" || !canAnimate {
            figure.removeAnimation(forKey: key)
        }
        eyes.forEach { $0.removeAllAnimations() }
        items.values.forEach { $0.removeAnimation(forKey: "oyna") }
        guard canAnimate, window != nil else {
            body.removeAnimation(forKey: "renk")
            items.values.forEach { $0.removeAllAnimations() }
            return
        }
        switch mood {
        case .music:
            figure.add(loop("transform.rotation.z", -0.07, 0.07, 0.42), forKey: "salla")
            figure.add(loop("transform.scale.y", 0.95, 1.02, 0.21), forKey: "nefes")
        case .happy:
            figure.add(loop("transform.translation.y", 0, 3, 0.24), forKey: "zıpla")
        case .sleep:
            figure.add(loop("transform.scale.y", 0.9, 0.97, 2.4), forKey: "nefes")
        case .peek, .idle, .focus:
            figure.add(loop("transform.scale.y", 0.97, 1, 1.7), forKey: "nefes")
            let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
            blink.values = [1, 1, 0.08, 1, 1, 0.08, 1, 0.08, 1, 1]
            blink.keyTimes = [0, 0.3, 0.308, 0.318, 0.78, 0.788, 0.798, 0.808, 0.818, 1]
            blink.duration = 11
            blink.repeatCount = .infinity
            blink.isRemovedOnCompletion = false
            eyes.forEach { $0.add(blink, forKey: "kırp") }
        }
        for (i, l) in items {
            if let a = play(i, size: l.bounds.width) { l.add(a, forKey: "oyna") }
        }
    }

    /// Eşyanın kendi kıpırtısı. Uzun aralar bilerek: sürekli oynayan şey göz yorar.
    private func play(_ item: CubbyItem, size: CGFloat) -> CAAnimation? {
        func keys(_ path: String, _ v: [CGFloat], _ t: [NSNumber], _ d: CFTimeInterval) -> CAAnimation {
            let a = CAKeyframeAnimation(keyPath: path)
            a.values = v
            a.keyTimes = t
            a.duration = d
            a.repeatCount = .infinity
            a.isAdditive = path != "transform.scale"
            a.calculationMode = .cubic
            a.isRemovedOnCompletion = false
            return a
        }
        switch item.motion {
        case .still: return nil
        case .type: return keys("transform.translation.y", [0, -0.04, 0, -0.04, 0, -0.04, 0, 0].map { $0 * size }, [0, 0.05, 0.1, 0.16, 0.21, 0.27, 0.32, 1], 2.6)
        case .sweep: return keys("transform.translation.x", [0, -0.3, -0.3, 0.05, 0, 0].map { $0 * size }, [0, 0.15, 0.3, 0.45, 0.5, 1], 4.2)
        case .wiggle: return keys("transform.rotation.z", [0, 0.2, -0.16, 0.2, -0.1, 0, 0], [0, 0.07, 0.14, 0.21, 0.28, 0.34, 1], 3.2)
        case .hop: return keys("transform.translation.y", [0, 0.16, 0, 0.07, 0, 0].map { $0 * size }, [0, 0.06, 0.12, 0.16, 0.2, 1], 3.6)
        case .sway: return keys("transform.rotation.z", [0, 0.1, 0, -0.1, 0], [0, 0.25, 0.5, 0.75, 1], 3.4)
        case .pulse: return keys("transform.scale", [1, 1.16, 1, 1.1, 1, 1], [0, 0.08, 0.16, 0.24, 0.32, 1], 1.9)
        }
    }

    private func hop() {
        guard canAnimate, window != nil else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.translation.y")
        a.values = [0, 5, 0, 2, 0]
        a.duration = 0.5
        a.timingFunctions = [.init(name: .easeOut), .init(name: .easeIn), .init(name: .easeOut), .init(name: .easeIn)]
        figure.add(a, forKey: "selam")
    }

    private func loop(_ key: String, _ from: CGFloat, _ to: CGFloat, _ duration: CFTimeInterval) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        a.autoreverses = true
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        a.isRemovedOnCompletion = false
        return a
    }

    private func followMouse() {
        guard canAnimate, let window, window.isVisible, !isHiddenOrHasHiddenAncestor, !eyes[0].isHidden else { return }
        let me = window.convertPoint(toScreen: convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil))
        let next = Self.gaze(from: me, to: NSEvent.mouseLocation)
        // Gözle görülmeyecek kayma için ekranı yeniden çizdirme.
        guard hypot(next.x - gaze.x, next.y - gaze.y) > 0.06 else { return }
        gaze = next
        placePupils(animated: true)
    }

    /// Bakış yönü, boyu en çok 1. Yakındaki farede gözler ortaya yaklaşır.
    static func gaze(from me: CGPoint, to mouse: CGPoint) -> CGPoint {
        let dx = mouse.x - me.x, dy = mouse.y - me.y, d = hypot(dx, dy)
        guard d > 0.5 else { return .zero }
        let k = min(1, d / 90) / d
        return CGPoint(x: dx * k, y: dy * k)
    }

    private func placePupils(animated: Bool) {
        let r = eyeRadius, reach = r * 0.4
        CATransaction.begin()
        if animated { CATransaction.setAnimationDuration(0.12) } else { CATransaction.setDisableActions(true) }
        pupils.forEach { $0.position = CGPoint(x: r + gaze.x * reach, y: r + gaze.y * reach) }
        CATransaction.commit()
    }
}

enum CubbySkins {
    static func image(for skin: CubbySkin) -> CGImage? {
        let resource = skin.imageResource
        return CubbyImages.layer(resource.name, subdir: resource.subdir)
    }
}

enum CubbyItems {
    static func image(_ i: CubbyItem) -> CGImage? {
        CubbyImages.layer(i.rawValue, subdir: "maskot/esya")
    }

    /// Boy / en.
    static func ratio(_ i: CubbyItem) -> CGFloat {
        guard let c = image(i), c.width > 0 else { return 1 }
        return CGFloat(c.height) / CGFloat(c.width)
    }
}
