import AppKit
import SwiftUI

/// Çentikte yaşayan Cubby: tek resim ve fareyi izleyen, kırpılıp kapanan gözler.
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
    private var hasOutfitImage = false

    var look = CubbyLook(mood: .idle) {
        didSet {
            guard look != oldValue else { return }
            if look.skin != oldValue.skin || look.outfit != oldValue.outfit {
                updateImage(animated: canAnimate && window != nil)
                needsLayout = true
            }
            apply()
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
        updateImage(animated: false)

        let nc = NotificationCenter.default
        guard animated else { apply(); return }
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

    private var artLayout: CubbyArt.Layout { CubbyArt.layout(in: bounds, dressed: hasOutfitImage) }

    private var eyeRadius: CGFloat { artLayout.body.height * 0.2 }

    private func updateImage(animated: Bool) {
        let skin = look.skin
        let outfit = look.outfit.flatMap(CubbyArt.image)
        hasOutfitImage = outfit != nil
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
        body.contents = outfit ?? image ?? CubbySkins.image(for: .mor)
        let darkLids = image != nil && [.beyaz, .buz, .krom, .sari].contains(skin)
        let stroke: CGColor = darkLids ? CGColor(red: 26.0 / 255, green: 16.0 / 255, blue: 48.0 / 255, alpha: 1) : .white
        lids.forEach { $0.strokeColor = stroke }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        let art = artLayout, b = art.body, h = b.height, r = eyeRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        figure.bounds = bounds
        figure.position = CGPoint(x: bounds.midX, y: 0)
        body.frame = art.image
        let ring = CGMutablePath()
        for i in 0..<2 {
            let c = CubbyArt.eye(i, in: b)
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
        let staticEyes = hasOutfitImage && look.outfit?.staticEyes == true
        eyes.forEach { $0.isHidden = staticEyes || closed }
        lids.forEach { $0.isHidden = staticEyes || !closed }
        glasses.isHidden = mood != .focus || hasOutfitImage
        CATransaction.commit()
        drawLids()
        followMouse()

        for key in figure.animationKeys() ?? [] where key != "selam" || !canAnimate {
            figure.removeAnimation(forKey: key)
        }
        eyes.forEach { $0.removeAllAnimations() }
        guard canAnimate, window != nil else {
            body.removeAnimation(forKey: "renk")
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
            if !staticEyes { eyes.forEach { $0.add(blink, forKey: "kırp") } }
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
        return CubbyImages.image(resource.name, subdir: resource.subdir)
    }
}

/// PNG tuvali ve içindeki 353 × 227 gövde. Koordinatlar alt kenardan ölçülür.
enum CubbyArt {
    static let imageSubdir = "maskot/tam"
    static let canvasSize = CGSize(width: 545, height: 495)
    static let bodyInCanvas = CGRect(x: 96, y: 64, width: 353, height: 227)

    struct Layout {
        let image: CGRect
        let body: CGRect
    }

    static func layout(in bounds: CGRect, dressed: Bool) -> Layout {
        let size = dressed ? canvasSize : bodyInCanvas.size
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let image = CGRect(x: bounds.midX - size.width * scale / 2, y: bounds.minY,
                           width: size.width * scale, height: size.height * scale)
        guard dressed else { return Layout(image: image, body: image) }
        let body = CGRect(x: image.minX + bodyInCanvas.minX * scale,
                          y: image.minY + bodyInCanvas.minY * scale,
                          width: bodyInCanvas.width * scale, height: bodyInCanvas.height * scale)
        return Layout(image: image, body: body)
    }

    static func eye(_ index: Int, in body: CGRect) -> CGPoint {
        CGPoint(x: body.minX + body.width * (index == 0 ? 0.345 : 0.625),
                y: body.minY + body.height * 0.52)
    }

    static func image(_ outfit: CubbyOutfit) -> CGImage? {
        CubbyImages.image(outfit.rawValue, subdir: imageSubdir)
    }
}
