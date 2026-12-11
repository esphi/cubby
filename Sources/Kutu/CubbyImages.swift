import AppKit
import ImageIO

enum CubbyImages {
    private static let layers: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 32
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()

    private static let corners = NSCache<NSString, NSImage>()
    // Paket içindeki eksik süsün yolu her çizimde tekrar aranmasın.
    private static let missingCorner = NSImage(size: .zero)

    static func layer(_ name: String, subdir: String) -> CGImage? {
        let key = "\(subdir)/\(name)" as NSString
        if let image = layers.object(forKey: key) { return image }
        guard let url = resourceURL(name, "png", subdir: subdir),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        layers.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    static func corner(_ name: String) -> NSImage? {
        let key = name as NSString
        if let image = corners.object(forKey: key) { return image === missingCorner ? nil : image }
        let image = resourceURL(name, "png", subdir: "maskot/kose").flatMap { NSImage(contentsOf: $0) }
        corners.setObject(image ?? missingCorner, forKey: key)
        return image
    }
}
