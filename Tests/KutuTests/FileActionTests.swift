import AppKit
import AVFoundation
import PDFKit
import XCTest
@testable import Kutu

/// Dosyalar ekranındaki her düğme, gerçek dosyayla.
final class FileActionTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cubby-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        FileActionRunner.outputOverride = dir
    }

    override func tearDown() {
        FileActionRunner.outputOverride = nil
        try? FileManager.default.removeItem(at: dir)
    }

    private func image(_ name: String, _ w: Int = 2400, _ h: Int = 1200, qr: String? = nil, text: String? = nil) throws -> URL {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        if let text { (text as NSString).draw(at: NSPoint(x: 100, y: 500), withAttributes: [.font: NSFont.systemFont(ofSize: 120), .foregroundColor: NSColor.black]) }
        if let qr {
            let f = CIFilter(name: "CIQRCodeGenerator")!
            f.setValue(Data(qr.utf8), forKey: "inputMessage")
            NSCIImageRep(ciImage: f.outputImage!.transformed(by: .init(scaleX: 16, y: 16))).draw(at: NSPoint(x: 200, y: 200))
        }
        NSGraphicsContext.restoreGraphicsState()
        let u = dir.appendingPathComponent(name)
        try rep.representation(using: .png, properties: [:])!.write(to: u)
        return u
    }

    private func size(_ u: URL) -> (Int, Int, String) {
        let s = CGImageSourceCreateWithURL(u as CFURL, nil)!
        let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as! [CFString: Any]
        return (p[kCGImagePropertyPixelWidth] as! Int, p[kCGImagePropertyPixelHeight] as! Int, CGImageSourceGetType(s)! as String)
    }

    func testFormatsAndShrinkKeepOriginal() async throws {
        let src = try image("a.png")
        for (a, type) in [(FileAction.toJPG, "public.jpeg"), (.toPNG, "public.png"), (.toHEIC, "public.heic")] {
            let r = await FileActionRunner.run(a, on: [src])
            let out = try XCTUnwrap(r.files.first, "\(a): \(r.message)")
            XCTAssertNotEqual(out, src, "asıl dosyanın üstüne yazılmaz")
            XCTAssertEqual(size(out).2, type)
            XCTAssertEqual(size(out).0, 2400)
        }
        let r = await FileActionRunner.run(.shrink, on: [src])
        XCTAssertEqual(size(try XCTUnwrap(r.files.first)).0, 1600)
        XCTAssertEqual(size(src).0, 2400)
        let clean = await FileActionRunner.run(.stripMetadata, on: [src])
        XCTAssertEqual(clean.files.count, 1)
    }

    func testPDF() async throws {
        let a = try image("a.png"), b = try image("b.png")
        let r = await FileActionRunner.run(.imagesToPDF, on: [a, b])
        let pdf = try XCTUnwrap(r.files.first)
        XCTAssertEqual(PDFDocument(url: pdf)?.pageCount, 2)
        let m = await FileActionRunner.run(.mergePDF, on: [pdf, pdf])
        XCTAssertEqual(PDFDocument(url: try XCTUnwrap(m.files.first))?.pageCount, 4)
    }

    func testVideo() async throws {
        let u = dir.appendingPathComponent("v.mov")
        let w = try AVAssetWriter(outputURL: u, fileType: .mov)
        let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1920, AVVideoHeightKey: 1080])
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: nil)
        w.add(i); w.startWriting(); w.startSession(atSourceTime: .zero)
        for f in 0..<30 {
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, nil, &pb)
            while !i.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            ad.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 30))
        }
        i.markAsFinished()
        await w.finishWriting()
        let s = await FileActionRunner.run(.compressVideo, on: [u])
        let small = AVURLAsset(url: try XCTUnwrap(s.files.first, s.message))
        let track = try await small.loadTracks(withMediaType: .video)[0]
        let dim = try await track.load(.naturalSize)
        XCTAssertEqual(dim.height, 720)
        let f = await FileActionRunner.run(.videoFrame, on: [u])
        XCTAssertEqual(size(try XCTUnwrap(f.files.first, f.message)).0, 1920)
    }

    func testEmptyPictureSaysSoInsteadOfFailingSilently() async throws {
        let src = try image("bos.png")
        for a in [FileAction.copyText, .readQR, .removeBackground] {
            let r = await FileActionRunner.run(a, on: [src])
            XCTAssertTrue(r.files.isEmpty)
            XCTAssertFalse(r.message.isEmpty)
        }
    }

    func testButtonsMatchTheFile() {
        let png = URL(fileURLWithPath: "/a/x.png"), jpg = URL(fileURLWithPath: "/a/x.jpg"), pdf = URL(fileURLWithPath: "/a/x.pdf"), txt = URL(fileURLWithPath: "/a/x.txt")
        XCTAssertTrue(FileAction.toPNG.pointless(for: [png]))
        XCTAssertFalse(FileAction.toPNG.pointless(for: [png, jpg]))
        XCTAssertTrue(FileAction.available(for: [png, pdf]).isEmpty)
        XCTAssertTrue(FileAction.available(for: [txt]).isEmpty)
        XCTAssertFalse(FileAction.available(for: [pdf]).contains(.mergePDF))
        XCTAssertTrue(FileAction.available(for: [pdf, pdf]).contains(.mergePDF))
    }

    @MainActor func testEveryTabHasAnEnglishName() {
        let old = Lang.setting
        defer { Lang.setting = old }
        for t in PanelTab.allCases {
            Lang.setting = "tr"; let tr = [t.hint, t.tip]
            Lang.setting = "en"; let en = [t.hint, t.tip]
            XCTAssertNotEqual(tr[0], en[0]); XCTAssertNotEqual(tr[1], en[1])
        }
        var s = Settings()
        s.gizliSekmeler = ["ana", "pano"]
        XCTAssertTrue(PanelTab.visible(s).contains(.ana), "Ana kapatılamaz")
        XCTAssertFalse(PanelTab.visible(s).contains(.pano))
    }
}
