import AppKit
import SwiftUI

/// Açık panelin süsü: alt köşelerde çizim, kenarlarda ışık, yazıların arkasında birkaç tane kar ya da yaprak.
/// Kıpırtı yalnız panel açıkken ve ekran sunucusunda döner.
enum PanelDecor: String, CaseIterable {
    case yilbasi, kar, kalp, bahar, yaz, sonbahar, cadilar, ramazan, bayrak

    var title: String {
        switch self {
        case .yilbasi: L("Yılbaşı")
        case .kar: L("Kar")
        case .kalp: L("Kalpler")
        case .bahar: L("Kiraz çiçeği")
        case .yaz: L("Deniz")
        case .sonbahar: L("Yapraklar")
        case .cadilar: L("Balkabakları")
        case .ramazan: L("Fenerler")
        case .bayrak: L("Kırmızı beyaz")
        }
    }

    /// Önce özel gün, yoksa mevsim.
    static func auto(_ date: Date, feast: Feast?, calendar: Calendar = .current) -> PanelDecor {
        switch feast {
        case .newYear, .newYearEve: return .yilbasi
        case .halloween: return .cadilar
        case .valentine: return .kalp
        case .national: return .bayrak
        case .ramadan, .bayram: return .ramazan
        case nil: break
        }
        switch calendar.component(.month, from: date) {
        case 12, 1, 2: return .kar
        case 3...5: return .bahar
        case 6...8: return .yaz
        default: return .sonbahar
        }
    }

    static func current(_ setting: String, date: Date = Date()) -> PanelDecor? {
        if let t = CommandLine.arguments.first(where: { $0.hasPrefix("--test-sus-") }) { return PanelDecor(rawValue: String(t.dropFirst(11))) }
        if setting == "kapali" { return nil }
        return PanelDecor(rawValue: setting) ?? auto(date, feast: Feast.on(date, turkey: Locale.current.region?.identifier == "TR"))
    }

    var bulbs: [NSColor] {
        switch self {
        case .yilbasi: [.init(srgbRed: 1, green: 0.36, blue: 0.34, alpha: 1), .init(srgbRed: 1, green: 0.79, blue: 0.3, alpha: 1), .init(srgbRed: 0.36, green: 0.84, blue: 0.5, alpha: 1), .init(srgbRed: 0.4, green: 0.7, blue: 1, alpha: 1)]
        case .ramazan: [.init(srgbRed: 1, green: 0.8, blue: 0.42, alpha: 1), .init(srgbRed: 1, green: 0.9, blue: 0.66, alpha: 1)]
        default: []
        }
    }

    /// Arkada süzülen parçacık; yoksa nil.
    var drift: NSColor? {
        switch self {
        case .kar, .yilbasi: .white
        case .bahar: .init(srgbRed: 1, green: 0.72, blue: 0.82, alpha: 1)
        case .sonbahar: .init(srgbRed: 1, green: 0.58, blue: 0.25, alpha: 1)
        case .kalp: .init(srgbRed: 1, green: 0.42, blue: 0.52, alpha: 1)
        default: nil
        }
    }
}

struct PanelDecorView: View {
    let decor: PanelDecor

    var body: some View {
        DecorLights(decor: decor).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Alt köşelere asılan çizim. Panelin dışına taşar ki içerideki yazının üstüne gelmesin.
struct PanelCorners: View {
    let decor: PanelDecor
    private let size: CGFloat = 88, out = CGSize(width: 17, height: 15)

    var body: some View {
        HStack {
            art.offset(x: -out.width, y: out.height)
            Spacer()
            art.scaleEffect(x: -1).offset(x: out.width, y: out.height)
        }
        .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var art: some View {
        if let i = CubbyImages.corner(decor.rawValue) {
            Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fit).frame(width: size, height: size, alignment: .bottomLeading)
        }
    }
}

private struct DecorLights: NSViewRepresentable {
    let decor: PanelDecor
    func makeNSView(context: Context) -> DecorLightsView { DecorLightsView() }
    func updateNSView(_ v: DecorLightsView, context: Context) { v.decor = decor }
}

final class DecorLightsView: NSView {
    var decor: PanelDecor? { didSet { if decor != oldValue { built = .zero; needsLayout = true } } }
    private var built = CGSize.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        built = .zero
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let decor, let layer, bounds.width > 200, bounds.height > 120, bounds.size != built else { return }
        built = bounds.size
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
        if let color = decor.drift, !still { drift(color).forEach(layer.addSublayer) }
        if !decor.bulbs.isEmpty { string(decor.bulbs, still: still).forEach(layer.addSublayer) }
    }

    /// Sol, alt ve sağ kenarı dolaşan ampuller.
    private func string(_ colors: [NSColor], still: Bool) -> [CALayer] {
        let inset: CGFloat = 5.5, r: CGFloat = 21, top = bounds.height - 48
        let left = inset, right = bounds.width - inset, bottom = inset + 1
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left, y: top))
        path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: right, y: bottom), radius: r)
        path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: top), radius: r)
        path.addLine(to: CGPoint(x: right, y: top))
        let wire = CAShapeLayer()
        wire.path = path
        wire.fillColor = nil
        wire.strokeColor = CGColor(red: 0.2, green: 0.36, blue: 0.26, alpha: 0.9)
        wire.lineWidth = 1
        var layers: [CALayer] = [wire]
        for (i, p) in Self.points(left: left, right: right, bottom: bottom, top: top, radius: r, step: 25).enumerated() {
            let b = CALayer(), c = colors[i % colors.count].cgColor
            b.bounds = CGRect(x: 0, y: 0, width: 5, height: 5)
            b.cornerRadius = 2.5
            b.position = p
            b.backgroundColor = c
            b.shadowColor = c
            b.shadowOpacity = 1
            b.shadowRadius = 4
            b.shadowOffset = .zero
            if !still {
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 1
                a.toValue = 0.28
                a.duration = 1.5
                a.autoreverses = true
                a.repeatCount = .infinity
                a.timeOffset = Double(i % colors.count) * 3 / Double(colors.count)
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                b.add(a, forKey: "yan")
            }
            layers.append(b)
        }
        return layers
    }

    /// Ampul yerleri: eşit aralıklı, köşelerde yay üstünde.
    static func points(left: CGFloat, right: CGFloat, bottom: CGFloat, top: CGFloat, radius r: CGFloat, step: CGFloat) -> [CGPoint] {
        let side = top - bottom - r, arc = r * .pi / 2, base = right - left - 2 * r, total = 2 * side + 2 * arc + base
        let n = max(1, Int((total / step).rounded()))
        return (0...n).map { i in
            var d = total * CGFloat(i) / CGFloat(n)
            if d <= side { return CGPoint(x: left, y: top - d) }
            d -= side
            if d <= arc { let t = d / r; return CGPoint(x: left + r - r * cos(t), y: bottom + r - r * sin(t)) }
            d -= arc
            if d <= base { return CGPoint(x: left + r + d, y: bottom) }
            d -= base
            if d <= arc { let t = d / r; return CGPoint(x: right - r + r * sin(t), y: bottom + r - r * cos(t)) }
            return CGPoint(x: right, y: bottom + r + d - arc)
        }
    }

    /// Sekmelerin altından aşağı süzülen taneler. Her biri döngünün başka yerinde başlar, açılınca hazır yağıyor olur.
    private func drift(_ color: NSColor) -> [CALayer] {
        let top = bounds.height - 84, n = 26
        return (0..<n).map { i in
            let k = Double(i), size = 2.5 + CGFloat(i * 7 % 5) * 0.7, d = CALayer()
            d.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            d.cornerRadius = size / 2
            d.backgroundColor = color.cgColor
            d.opacity = 0
            d.position = CGPoint(x: bounds.width * (CGFloat(i) + 0.5) / CGFloat(n), y: top)
            let fall = CABasicAnimation(keyPath: "transform.translation.y")
            fall.fromValue = 0
            fall.toValue = -(top - 12)
            let sway = CAKeyframeAnimation(keyPath: "transform.translation.x")
            sway.values = [0, 14, -8, 10, 0]
            sway.calculationMode = .cubic
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.5, 0.4, 0]
            fade.keyTimes = [0, 0.12, 0.8, 1]
            let g = CAAnimationGroup()
            g.animations = [fall, sway, fade]
            g.duration = 13 + Double(i * 5 % 7)
            g.repeatCount = .infinity
            g.timeOffset = g.duration * (k * 0.618).truncatingRemainder(dividingBy: 1)
            d.add(g, forKey: "süzül")
            return d
        }
    }
}
