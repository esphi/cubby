import AppKit
import CryptoKit
import ImageIO
import Vision

struct ClipboardPNG {
    let data: Data
    let preview: CGImage?
    var memoryCost: Int { data.count + (preview.map { $0.bytesPerRow * $0.height } ?? 0) }

    init(_ data: Data) {
        self.data = data
        let source = CGImageSourceCreateWithData(data as CFData, nil)
        preview = source.flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 700,
            ] as CFDictionary)
        }
    }

    static func encode(_ data: Data) -> (image: ClipboardPNG, hash: String, text: String)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return nil }
        let hash = SHA256.hash(data: png).prefix(8).map { String(format: "%02x", $0) }.joined()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["tr-TR", "en-US"]
        try? VNImageRequestHandler(cgImage: cg).perform([request])
        let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        return (ClipboardPNG(png), hash, String(text.prefix(4000)))
    }
}

/// Pano geçmişinin yazma ve silme işlemleri sırayla gerçekleşir.
final class ClipboardFiles: @unchecked Sendable {
    let index: URL
    private let directory: URL
    private let queue = DispatchQueue(label: "Cubby.pano-disk", qos: .utility)
    private let policy = NSLock()
    private var persistent: Bool
    private var written = Set<String>()

    init(root: URL, persistent: Bool) {
        self.persistent = persistent
        index = root.appendingPathComponent("pano.json")
        directory = root.appendingPathComponent("pano-resim", isDirectory: true)
    }

    func setPersistent(_ on: Bool) {
        policy.withLock { persistent = on }
    }

    func url(for name: String) -> URL? {
        guard name == (name as NSString).lastPathComponent, name.lowercased().hasSuffix(".png"),
              !name.utf8.contains(0) else { return nil }
        return directory.appendingPathComponent(name)
    }

    private var safeDirectory: Bool {
        let values = try? directory.resourceValues(forKeys: [.isSymbolicLinkKey])
        return values?.isSymbolicLink != true
    }

    func existingURL(for name: String) -> URL? {
        guard safeDirectory, let url = url(for: name),
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink == false else { return nil }
        return url
    }

    func register(_ names: Set<String>) {
        queue.async { self.written = names }
    }

    func write(_ png: Data, named name: String, completion: @escaping @MainActor (Bool) -> Void) {
        queue.async {
            let written = self.policy.withLock {
                guard self.persistent, self.safeDirectory, let url = self.url(for: name) else { return false }
                do {
                    try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
                    try png.write(to: url, options: .atomic)
                    return true
                } catch { return false }
            }
            if written { self.written.insert(name) }
            DispatchQueue.main.async { completion(written) }
        }
    }

    func save(_ entries: [ClipboardHistory.Entry]) {
        queue.async {
            self.policy.withLock {
                guard self.persistent else { return }
                let stored = entries.filter { entry in
                    guard let name = entry.image else { return true }
                    return self.written.contains(name)
                }
                if let data = try? JSONEncoder().encode(stored) {
                    try? data.write(to: self.index, options: [.atomic, .completeFileProtection])
                }
            }
        }
    }

    func remove(_ names: [String]) {
        guard !names.isEmpty else { return }
        queue.async {
            self.written.subtract(names)
            for name in names {
                if let url = self.existingURL(for: name) { try? FileManager.default.removeItem(at: url) }
            }
        }
    }

    func clean(keeping names: Set<String>, removeIndex: Bool) {
        queue.async {
            let manager = FileManager.default
            if removeIndex {
                self.written.removeAll()
                try? manager.removeItem(at: self.index)
            }
            guard (try? self.directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]))?.isSymbolicLink == false,
                  let urls = try? manager.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return }
            for url in urls where url.pathExtension.lowercased() == "png" && !names.contains(url.lastPathComponent) {
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                      values.isRegularFile == true, values.isSymbolicLink == false else { continue }
                try? manager.removeItem(at: url)
            }
        }
    }
}
