import ImageIO
import SwiftUI

enum CubbyThumbnail: Hashable {
    case look(CubbyLook)
    case skin(CubbySkin)
    case item(CubbyItem)

    private final class Key: NSObject {
        let value: CubbyThumbnail

        init(_ value: CubbyThumbnail) { self.value = value }

        override var hash: Int { value.hashValue }

        override func isEqual(_ object: Any?) -> Bool {
            (object as? Key)?.value == value
        }
    }

    private static let cache: NSCache<Key, CGImage> = {
        let cache = NSCache<Key, CGImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()
    private static let queue = DispatchQueue(label: "Cubby önizlemeleri", qos: .userInitiated)

    var readyImage: CGImage? { Self.cache.object(forKey: Key(self)) }

    func image() async -> CGImage? {
        if let image = readyImage { return image }
        guard !Task.isCancelled else { return nil }
        return await withCheckedContinuation { continuation in
            Self.queue.async {
                continuation.resume(returning: self.cachedImage())
            }
        }
    }

    // Yalnız önizleme kuyruğunda çağrılır. Bileşik görünüm de aynı küçük resimleri kullanır.
    private func cachedImage(for key: Key) -> CGImage? {
        if let image = Self.cache.object(forKey: key) { return image }
        guard let image = render() else { return nil }
        Self.cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    private func cachedImage() -> CGImage? { cachedImage(for: Key(self)) }

    private func render() -> CGImage? {
        switch self {
        case .skin(let skin):
            let resource = skin.imageResource
            return Self.load(resource.name, subdir: resource.subdir)
                ?? (skin == .mor ? nil : Self.skin(.mor).cachedImage())
        case .item(let item):
            return Self.load(item.rawValue, subdir: "maskot/esya")
        case .look(let look):
            return Self.draw(look)
        }
    }

    private static func load(_ name: String, subdir: String) -> CGImage? {
        guard let url = resourceURL(name, "png", subdir: subdir),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 144,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    private static func draw(_ look: CubbyLook) -> CGImage? {
        let height = 88
        let width = Int((CGFloat(height) * CubbyLive.aspect).rounded())
        guard let body = Self.skin(look.skin).cachedImage(),
              let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.interpolationQuality = .high
        let bounds = CGRect(x: 0, y: 0, width: width, height: height).insetBy(dx: 4, dy: 4)
        let figure = look.bodyRect(in: bounds, headroom: 0.98, sideRoom: 0.94)
        canvas.draw(body, in: figure)
        for item in look.items where item.behindEyes || item.slot == .neck {
            draw(item, in: figure, on: canvas)
        }
        drawEyes(look, in: figure, on: canvas)
        for item in look.items where !item.behindEyes && item.slot != .neck {
            draw(item, in: figure, on: canvas)
        }
        return canvas.makeImage()
    }

    private static func draw(_ item: CubbyItem, in body: CGRect, on canvas: CGContext) {
        guard let image = Self.item(item).cachedImage() else { return }
        let p = item.place
        let width = body.width * p.width
        let height = width * CGFloat(image.height) / CGFloat(image.width)
        canvas.saveGState()
        canvas.translateBy(x: body.minX + body.width * p.x, y: body.minY + body.height * p.y)
        canvas.rotate(by: p.angle * .pi / 180)
        canvas.setAlpha(CGFloat(item.opacity))
        canvas.draw(image, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        canvas.restoreGState()
    }

    private static func drawEyes(_ look: CubbyLook, in body: CGRect, on canvas: CGContext) {
        let pupilColor = CGColor(red: 0.05, green: 0.03, blue: 0.12, alpha: 1)
        let r = body.height * 0.2
        for x in [0.345, 0.625] {
            let eye = CGPoint(x: body.minX + body.width * x, y: body.minY + body.height * 0.52)
            if [.sleep, .happy, .music].contains(look.mood) {
                let lightSkin = [CubbySkin.beyaz, .buz, .krom, .sari].contains(look.skin)
                let half = r * 0.72
                let bend = look.mood == .sleep ? -half : half
                canvas.setStrokeColor(CGColor(gray: lightSkin ? 0.10 : 1, alpha: 1))
                canvas.setLineCap(.round)
                canvas.setLineWidth(body.height * 0.075)
                canvas.move(to: CGPoint(x: eye.x - half, y: eye.y - bend * 0.3))
                canvas.addQuadCurve(to: CGPoint(x: eye.x + half, y: eye.y - bend * 0.3),
                                    control: CGPoint(x: eye.x, y: eye.y + bend * 1.1))
                canvas.strokePath()
            } else {
                canvas.setFillColor(CGColor(gray: 1, alpha: 1))
                canvas.fillEllipse(in: CGRect(x: eye.x - r, y: eye.y - r, width: 2 * r, height: 2 * r))
                let pupil = r * 0.62
                canvas.setFillColor(pupilColor)
                canvas.fillEllipse(in: CGRect(x: eye.x - pupil, y: eye.y - pupil, width: 2 * pupil, height: 2 * pupil))
                canvas.setFillColor(CGColor(gray: 1, alpha: 1))
                canvas.fillEllipse(in: CGRect(x: eye.x + 0.05 * pupil, y: eye.y + 0.05 * pupil,
                                              width: 0.6 * pupil, height: 0.6 * pupil))
            }
        }
    }
}

struct CubbyStill: View {
    let source: CubbyThumbnail
    @State private var loaded: (source: CubbyThumbnail, image: CGImage)?

    var body: some View {
        let current = loaded?.source == source ? loaded?.image : nil
        let image = current ?? source.readyImage
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                Color.clear
            }
        }
        .task(id: source) {
            guard let image = await source.image(), !Task.isCancelled else { return }
            loaded = (source, image)
        }
    }
}
