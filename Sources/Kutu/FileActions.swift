import AppKit
import AVFoundation
import CoreImage
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Rafa bırakılan dosyalar için tek tıkla işlemler (Nashi'den ilham, MIT © Orkun Işıtmak).
/// Hepsi Mac'in kendi çatılarıyla, cihaz içinde; sonuç İndirilenler/Cubby'ye yazılır.
enum FileAction: String, CaseIterable, Identifiable {
    case toJPG, toPNG, toHEIC, shrink, stripMetadata, removeBackground, copyText, readQR
    case imagesToPDF, mergePDF, compressVideo, videoFrame

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toJPG: return L("JPG yap")
        case .toPNG: return L("PNG yap")
        case .toHEIC: return L("HEIC yap")
        case .shrink: return L("Küçült")
        case .stripMetadata: return L("Konumu ve bilgileri sil")
        case .removeBackground: return L("Arka planı sil")
        case .copyText: return L("Yazıyı kopyala")
        case .readQR: return L("QR'ı oku")
        case .imagesToPDF: return L("PDF yap")
        case .mergePDF: return L("PDF'leri birleştir")
        case .compressVideo: return L("Videoyu küçült")
        case .videoFrame: return L("Kare al")
        }
    }

    var icon: String {
        switch self {
        case .toJPG, .toPNG, .toHEIC: return "photo"
        case .shrink: return "arrow.down.right.and.arrow.up.left"
        case .stripMetadata: return "location.slash"
        case .removeBackground: return "person.crop.rectangle"
        case .copyText: return "text.viewfinder"
        case .readQR: return "qrcode.viewfinder"
        case .imagesToPDF: return "doc.richtext"
        case .mergePDF: return "doc.on.doc"
        case .compressVideo: return "film"
        case .videoFrame: return "camera.viewfinder"
        }
    }

    enum Kind { case image, pdf, video, other }

    static func kind(_ url: URL) -> Kind {
        guard let t = UTType(filenameExtension: url.pathExtension.lowercased()) else { return .other }
        if t.conforms(to: .image) { return .image }
        if t.conforms(to: .pdf) { return .pdf }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
        return .other
    }

    /// Seçili dosyalara uyan eylemler.
    static func available(for urls: [URL]) -> [FileAction] {
        guard !urls.isEmpty else { return [] }
        let kinds = Set(urls.map(kind))
        if kinds == [.image] {
            var a: [FileAction] = [.toJPG, .toPNG, .toHEIC, .shrink, .stripMetadata, .removeBackground, .copyText, .readQR]
            if urls.count > 1 { a.insert(.imagesToPDF, at: 0) } else { a.append(.imagesToPDF) }
            return a
        }
        if kinds == [.pdf] { return urls.count > 1 ? [.mergePDF, .copyText] : [.copyText] }
        if kinds == [.video] { return [.compressVideo, .videoFrame] }
        return []
    }
}

struct ActionResult {
    var files: [URL] = []
    var text: String?
    var message: String
}

enum FileActionRunner {
    /// Testler kendi klasörünü verir.
    nonisolated(unsafe) static var outputOverride: URL?

    static var outputDir: URL {
        let d = outputOverride ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0].appendingPathComponent("Cubby", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// Aynı adlı dosyanın üstüne yazmaz: "ad 2.jpg" gibi yeni ad bulur.
    static func target(_ base: String, _ ext: String) -> URL {
        var u = outputDir.appendingPathComponent("\(base).\(ext)")
        var i = 2
        while FileManager.default.fileExists(atPath: u.path) {
            u = outputDir.appendingPathComponent("\(base) \(i).\(ext)")
            i += 1
        }
        return u
    }

    static func run(_ action: FileAction, on urls: [URL]) async -> ActionResult {
        do {
            switch action {
            case .toJPG: return try convert(urls, type: .jpeg, ext: "jpg")
            case .toPNG: return try convert(urls, type: .png, ext: "png")
            case .toHEIC: return try convert(urls, type: .heic, ext: "heic")
            case .shrink: return try convert(urls, type: .jpeg, ext: "jpg", maxSide: 1600, quality: 0.78, suffix: L(" küçük"))
            case .stripMetadata: return try convert(urls, type: nil, ext: nil, strip: true, suffix: L(" temiz"))
            case .removeBackground: return try removeBackground(urls)
            case .copyText: return try await recognizeText(urls)
            case .readQR: return try readQR(urls)
            case .imagesToPDF: return try imagesToPDF(urls)
            case .mergePDF: return try mergePDF(urls)
            case .compressVideo: return try await compressVideo(urls)
            case .videoFrame: return try await videoFrame(urls)
            }
        } catch {
            return ActionResult(message: L("Olmadı: %@", error.localizedDescription))
        }
    }

    // MARK: Resim

    private static func convert(_ urls: [URL], type: UTType?, ext: String?, maxSide: CGFloat? = nil,
                                quality: Double = 0.9, strip: Bool = true, suffix: String = "") throws -> ActionResult {
        var out: [URL] = []
        for u in urls {
            guard let src = CGImageSourceCreateWithURL(u as CFURL, nil),
                  let srcType = CGImageSourceGetType(src) else { continue }
            let outType = type.map { $0.identifier as CFString } ?? srcType
            let e = ext ?? u.pathExtension
            let dst = target(u.deletingPathExtension().lastPathComponent + suffix, e)
            guard let d = CGImageDestinationCreateWithURL(dst as CFURL, outType, 1, nil) else { continue }
            var image: CGImage?
            if let maxSide {
                let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                             kCGImageSourceThumbnailMaxPixelSize: maxSide,
                                             kCGImageSourceCreateThumbnailWithTransform: true]
                image = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
            } else {
                image = CGImageSourceCreateImageAtIndex(src, 0, nil)
            }
            guard let image else { continue }
            var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
            if !strip, let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                props.merge(p) { a, _ in a }
            } else if let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                      let o = p[kCGImagePropertyOrientation] {
                // Yalnız yön kalsın; konum, kamera, tarih bilgileri gitsin.
                props[kCGImagePropertyOrientation] = o
            }
            CGImageDestinationAddImage(d, image, props as CFDictionary)
            if CGImageDestinationFinalize(d) { out.append(dst) }
        }
        guard !out.isEmpty else { return ActionResult(message: L("Bu dosya çevrilemedi")) }
        return ActionResult(files: out, message: L("%ld dosya hazır · İndirilenler/Cubby", out.count))
    }

    private static func removeBackground(_ urls: [URL]) throws -> ActionResult {
        var out: [URL] = []
        for u in urls {
            guard let ci = CIImage(contentsOf: u, options: [.applyOrientationProperty: true]) else { continue }
            let req = VNGenerateForegroundInstanceMaskRequest()
            let handler = VNImageRequestHandler(ciImage: ci)
            try handler.perform([req])
            guard let r = req.results?.first else { continue }
            let mask = try r.generateScaledMaskForImage(forInstances: r.allInstances, from: handler)
            let maskImage = CIImage(cvPixelBuffer: mask)
            let cut = ci.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: maskImage,
            ])
            let ctx = CIContext()
            let dst = target(u.deletingPathExtension().lastPathComponent + L(" dekupe"), "png")
            try ctx.writePNGRepresentation(of: cut, to: dst, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
            out.append(dst)
        }
        guard !out.isEmpty else { return ActionResult(message: L("Ön planda bir şey bulunamadı")) }
        return ActionResult(files: out, message: L("Arka plan silindi · İndirilenler/Cubby"))
    }

    private static func recognizeText(_ urls: [URL]) async throws -> ActionResult {
        var parts: [String] = []
        for u in urls {
            var images: [CGImage] = []
            if FileAction.kind(u) == .pdf, let doc = PDFDocument(url: u) {
                // PDF'de metin katmanı varsa doğrudan al.
                if let s = doc.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { parts.append(s); continue }
                for i in 0..<min(doc.pageCount, 20) {
                    if let p = doc.page(at: i) {
                        let img = p.thumbnail(of: CGSize(width: 1600, height: 2200), for: .mediaBox)
                        if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) { images.append(cg) }
                    }
                }
            } else if let src = CGImageSourceCreateWithURL(u as CFURL, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                images.append(cg)
            }
            for cg in images {
                let req = VNRecognizeTextRequest()
                req.recognitionLevel = .accurate
                req.recognitionLanguages = ["tr-TR", "en-US"]
                req.usesLanguageCorrection = true
                try VNImageRequestHandler(cgImage: cg).perform([req])
                let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                if !lines.isEmpty { parts.append(lines.joined(separator: "\n")) }
            }
        }
        let text = parts.joined(separator: "\n\n")
        guard !text.isEmpty else { return ActionResult(message: L("Yazı bulunamadı")) }
        await MainActor.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        return ActionResult(text: text, message: L("Yazı panoya kopyalandı (%ld karakter)", text.count))
    }

    private static func readQR(_ urls: [URL]) throws -> ActionResult {
        var found: [String] = []
        for u in urls {
            guard let src = CGImageSourceCreateWithURL(u as CFURL, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            let req = VNDetectBarcodesRequest()
            try VNImageRequestHandler(cgImage: cg).perform([req])
            found += (req.results ?? []).compactMap(\.payloadStringValue)
        }
        guard !found.isEmpty else { return ActionResult(message: L("QR ya da barkod bulunamadı")) }
        let text = found.joined(separator: "\n")
        DispatchQueue.main.async {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        return ActionResult(text: text, message: L("Okundu ve panoya kopyalandı"))
    }

    // MARK: PDF

    private static func imagesToPDF(_ urls: [URL]) throws -> ActionResult {
        let doc = PDFDocument()
        for u in urls {
            if let img = NSImage(contentsOf: u), let page = PDFPage(image: img) { doc.insert(page, at: doc.pageCount) }
        }
        guard doc.pageCount > 0 else { return ActionResult(message: L("PDF yapılamadı")) }
        let dst = target(urls.count == 1 ? urls[0].deletingPathExtension().lastPathComponent : L("Resimler"), "pdf")
        guard doc.write(to: dst) else { return ActionResult(message: L("PDF yazılamadı")) }
        return ActionResult(files: [dst], message: L("%ld sayfalık PDF hazır", doc.pageCount))
    }

    private static func mergePDF(_ urls: [URL]) throws -> ActionResult {
        let out = PDFDocument()
        for u in urls {
            guard let d = PDFDocument(url: u) else { continue }
            for i in 0..<d.pageCount { if let p = d.page(at: i) { out.insert(p, at: out.pageCount) } }
        }
        let dst = target(L("Birleşik"), "pdf")
        guard out.pageCount > 0, out.write(to: dst) else { return ActionResult(message: L("Birleştirilemedi")) }
        return ActionResult(files: [dst], message: L("%ld PDF birleşti · %ld sayfa", urls.count, out.pageCount))
    }

    // MARK: Video

    private static func compressVideo(_ urls: [URL]) async throws -> ActionResult {
        var out: [URL] = []
        for u in urls {
            let asset = AVURLAsset(url: u)
            guard let s = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1280x720) else { continue }
            let dst = target(u.deletingPathExtension().lastPathComponent + L(" küçük"), "mp4")
            try await s.export(to: dst, as: .mp4)
            out.append(dst)
        }
        guard !out.isEmpty else { return ActionResult(message: L("Video küçültülemedi")) }
        let size = out.compactMap { (try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }.reduce(0, +)
        return ActionResult(files: out, message: L("Hazır · %@", byteText(Int64(size))))
    }

    private static func videoFrame(_ urls: [URL]) async throws -> ActionResult {
        var out: [URL] = []
        for u in urls {
            let asset = AVURLAsset(url: u)
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            let dur = try await asset.load(.duration)
            let (cg, _) = try await gen.image(at: CMTime(seconds: dur.seconds / 2, preferredTimescale: 600))
            let dst = target(u.deletingPathExtension().lastPathComponent + L(" kare"), "png")
            if let d = CGImageDestinationCreateWithURL(dst as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(d, cg, nil)
                if CGImageDestinationFinalize(d) { out.append(dst) }
            }
        }
        guard !out.isEmpty else { return ActionResult(message: L("Kare alınamadı")) }
        return ActionResult(files: out, message: L("Ortadaki kare alındı"))
    }
}
