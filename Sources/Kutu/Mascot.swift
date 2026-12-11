import AppKit
import SwiftUI

/// Canlı Cubby'nin duruşları.
enum MascotMood: Hashable {
    case peek, idle, happy, sleep, music, focus
}

enum MascotImages {
    /// Önizleme modu (`cacheDisplay`) katman içeriğini yakalayamadığı için düz resim çizer.
    nonisolated(unsafe) static var staticRender = false

    /// Hakkında bölümünde kullanılan sabit poz.
    static let happy: NSImage? = resourceURL("happy", "png", subdir: "maskot").flatMap(NSImage.init(contentsOf:))

    static var aspect: CGFloat {
        guard let size = happy?.size, size.height > 0 else { return 1.2 }
        return size.width / size.height
    }
}

struct MascotView: View {
    let height: CGFloat

    var body: some View {
        Group {
            if MascotImages.staticRender {
                if let image = MascotImages.happy {
                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                }
            } else {
                MascotLayerView()
            }
        }
        .frame(width: height * MascotImages.aspect, height: height)
        .accessibilityLabel("Cubby")
    }
}

private struct MascotLayerView: NSViewRepresentable {
    func makeNSView(context: Context) -> MascotNSView { MascotNSView() }
    func updateNSView(_ view: MascotNSView, context: Context) {}
}

private final class MascotNSView: NSView {
    private let sprite = CALayer()
    private var powerObserver: NSObjectProtocol?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer = CALayer()
        sprite.contentsGravity = .resizeAspect
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        layer?.addSublayer(sprite)
        powerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHop() }
        }
        updateContents()
        updateHop()
    }

    deinit {
        if let powerObserver { NotificationCenter.default.removeObserver(powerObserver) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.bounds = bounds
        sprite.position = CGPoint(x: bounds.midX, y: 0)
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateContents()
    }

    private func updateContents() {
        let scale = window?.backingScaleFactor ?? 2
        sprite.contentsScale = scale
        sprite.contents = MascotImages.happy?.layerContents(forContentsScale: scale)
    }

    private func updateHop() {
        sprite.removeAnimation(forKey: "zıpla")
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        let hop = CABasicAnimation(keyPath: "transform.translation.y")
        hop.fromValue = 0
        hop.toValue = 2.5
        hop.duration = 0.3
        hop.autoreverses = true
        hop.repeatCount = .infinity
        hop.timingFunction = CAMediaTimingFunction(name: .easeOut)
        hop.isRemovedOnCompletion = false
        sprite.add(hop, forKey: "zıpla")
    }
}
