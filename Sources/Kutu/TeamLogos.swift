import AppKit
import SwiftUI

/// Takım armaları: adresi maç verisiyle gelir (rakipler dahil).
/// Bir kez indirilir, önbellekte tutulur; sonra internetsiz de görünür.
@MainActor
final class TeamLogos: ObservableObject {
    static let shared = TeamLogos()

    @Published private(set) var images: [String: NSImage] = [:]
    private var loading: Set<String> = []

    /// Daha önce indirilen armalar açılışta belleğe alınır: ilk karede hazır, yanıp sönmez.
    init() {
        let dir = Self.cacheURL("x").deletingLastPathComponent()
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "png" {
            if let d = try? Data(contentsOf: f), let img = NSImage(data: d) {
                images[f.deletingPathExtension().lastPathComponent] = img
            }
        }
    }

    private var urls: [String: URL] = [:]

    func register(_ id: String, _ logo: String) {
        guard urls[id] == nil, let u = URL(string: logo), u.scheme == "https" else { return }
        urls[id] = u
        if images[id] == nil { load(id) }
    }

    private nonisolated static func cacheURL(_ id: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("armalar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Ad ağdan gelir: klasör dışına çıkamasın.
        return dir.appendingPathComponent(id.filter { $0.isLetter || $0.isNumber || $0 == "-" } + ".png")
    }

    func image(_ id: String) -> NSImage? {
        guard !id.isEmpty else { return nil }
        if let i = images[id] { return i }
        load(id)
        return nil
    }

    private func load(_ id: String) {
        guard MusicDemo.active == nil, !loading.contains(id), let url = urls[id] else { return }
        loading.insert(id)
        let file = Self.cacheURL(id)
        if let d = try? Data(contentsOf: file), let img = NSImage(data: d) {
            DispatchQueue.main.async { self.images[id] = img }
            return
        }
        Task.detached(priority: .utility) {
            var r = URLRequest(url: url, timeoutInterval: 10)
            r.setValue("Cubby/1.0 (macOS notch app)", forHTTPHeaderField: "User-Agent")
            guard let (d, resp) = try? await URLSession.shared.data(for: r),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let big = NSImage(data: d) else {
                await MainActor.run { _ = TeamLogos.shared.loading.remove(id) }
                return
            }
            // Büyük arma notch için fazla: 128 px'e indirip sakla.
            let small = Self.resized(big, to: 128)
            if let png = small.flatMap(Self.png) { try? png.write(to: file, options: .atomic) }
            await MainActor.run { TeamLogos.shared.images[id] = small ?? big }
        }
    }

    private nonisolated static func resized(_ img: NSImage, to side: CGFloat) -> NSImage? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        img.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: NSSize(width: side, height: side))
        out.addRepresentation(rep)
        return out
    }

    private nonisolated static func png(_ img: NSImage) -> Data? {
        (img.representations.first as? NSBitmapImageRep)?.representation(using: .png, properties: [:])
    }
}

/// Takım arması; yüklenene kadar takım kısaltması yazan yuvarlak durur (boşluk kalmaz).
struct TeamLogo: View {
    let id: String
    var abbr: String = ""
    var size: CGFloat = 18
    @ObservedObject private var logos = TeamLogos.shared

    var body: some View {
        Group {
            if let img = logos.image(id) {
                Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    // Koyu armalar siyah notch'ta kaybolmasın.
                    .shadow(color: .white.opacity(0.7), radius: 0.8)
            } else {
                Circle().fill(Color.white.opacity(0.12))
                    .overlay(Text(abbr.prefix(3)).font(.system(size: size * 0.32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(abbr)
    }
}

/// Skor kaynağının şartı: verinin göründüğü yerde bağlantı.
struct SportScoreLink: View {
    var body: some View {
        Link("SportScore", destination: URL(string: "https://sportscore.com/")!)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.white.opacity(0.5))
            .help(L("Skorlar SportScore'dan"))
    }
}
