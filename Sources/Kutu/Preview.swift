import AppKit
import SwiftUI

/// Geliştirme: `--onizle <klasör>` ile panelin her sekmesini ekran dışında PNG'ye çizer ve çıkar.
@MainActor
enum PreviewRenderer {
    /// Gardırop tek başına çizilirken panel, hesaplar ve ağ servisleri kurulmaz.
    static func runCubbyOnly() -> Bool {
        let args = CommandLine.arguments
        guard args.contains("--onizle-cubby"),
              let i = args.firstIndex(of: "--onizle"), i + 1 < args.count else { return false }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try renderCubby(to: dir.appendingPathComponent("cubby.png"))
        } catch {
            fputs("Cubby önizlemesi: \(error)\n", stderr)
            exit(1)
        }
        return true
    }

    static func runIfRequested(_ c: NotchController) -> Bool {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--onizle"), i + 1 < args.count else { return false }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Ayar didSet'i Lang.setting'i yeniden yazdığı için dil ayarın kendisinden verilir (önizlemede kaydedilmez).
        if args.contains("--onizle-en") { c.store.settings.arayuzDili = "en" }
        // `--onizle-sec <resim>`: yazıyı gerçekten okur, yerel yapay zekâyı gerçekten çalıştırır.
        if let k = args.firstIndex(of: "--onizle-sec"), k + 1 < args.count {
            Task { await pick(c, URL(fileURLWithPath: args[k + 1]), dir) }
            return true
        }
        if c.store.settings.sehir.isEmpty { c.store.settings.sehir = "İstanbul" }
        c.weather.setCity(c.store.settings.sehir)
        c.market.refresh(force: true)
        MascotImages.staticRender = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if args.contains("--onizle-raf") {
                // KUTU_ORNEK: rafa konacak örnek dosyaların klasörü.
                let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KUTU_ORNEK"] ?? FileManager.default.currentDirectoryPath)
                let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
                c.shelf.add(files.filter { !$0.hasDirectoryPath }.sorted { $0.path < $1.path })
                RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            }
            if args.contains("--onizle-ev") {
                c.agents.setEnabled(true)
                c.ai.refresh()
                RunLoop.main.run(until: Date().addingTimeInterval(4))
            }
            // `--onizle-pano <satır>...`: tanıtım filmi için panoya sırayla örnek yazı koyar (gerçek panoyu değiştirir).
            if let k = args.firstIndex(of: "--onizle-pano") {
                c.clipboard.configure(c.store.settings)
                for s in args[(k + 1)...].prefix(while: { !$0.hasPrefix("--") }) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(s, forType: .string)
                    RunLoop.main.run(until: Date().addingTimeInterval(3.3))
                }
            }
            if args.contains("--onizle-ekran") {
                c.screenshots.enable()
                UserDefaults.standard.set(true, forKey: "rafGorunum")
                RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            }
            if args.contains("--onizle-mac") {
                c.store.settings.takimlar = ["galatasaray", "fenerbahce"]
                c.matches.previewLive()
                RunLoop.main.run(until: Date().addingTimeInterval(3))
            }
            for tab in PanelTab.allCases {
                c.tab = tab
                render(OpenPanel(c: c, store: c.store), size: c.shapeSizeOpen(), to: dir.appendingPathComponent("sekme-\(tab.rawValue).png"))
            }
            render(ClosedActivity(c: c, media: c.media, focus: c.focus, agenda: c.agenda, privacy: c.privacy),
                   size: CGSize(width: c.metrics.width + c.leftSide + c.rightSide, height: c.metrics.height),
                   to: dir.appendingPathComponent("kapali-once.png"))
            for (name, hovered) in [("bolme", nil), ("bolme-jpg", 0)] as [(String, Int?)] {
                render(DropZonesView(actions: [.toJPG, .shrink, .removeBackground, .imagesToPDF], hovered: hovered, fileCount: 1).padding(10),
                       size: CGSize(width: c.shapeSizeOpen().width, height: c.shapeSizeOpen().height - 86), to: dir.appendingPathComponent("\(name).png"))
            }
            if args.contains("--onizle-odak") { c.focus.start(minutes: 25) }
            RunLoop.main.run(until: Date().addingTimeInterval(1.2))
            render(ClosedActivity(c: c, media: c.media, focus: c.focus, agenda: c.agenda, privacy: c.privacy),
                   size: CGSize(width: c.metrics.width + c.leftSide + c.rightSide, height: c.metrics.height),
                   to: dir.appendingPathComponent("kapali.png"))
            try? renderCubby(to: dir.appendingPathComponent("cubby.png"))
            render(DropZonesView(actions: [.toJPG, .shrink, .removeBackground, .imagesToPDF], hovered: 1, fileCount: 2).padding(10),
                   size: CGSize(width: 780, height: 270), to: dir.appendingPathComponent("birakma.png"))
            c.settingsOpen = true
            render(OpenPanel(c: c, store: c.store), size: c.shapeSizeOpen(), to: dir.appendingPathComponent("ayarlar.png"))
            for pane in SettingsView.Pane.allCases {
                render(SettingsView(store: c.store, pane: pane).padding(10), size: CGSize(width: 836, height: 330), to: dir.appendingPathComponent("ayar-\(pane.rawValue).png"))
            }
            c.store.settings.kedi = true
            c.store.settings.cubbyGiyinsin = false
            c.store.settings.cubbyOutfit = .yumurta
            render(SettingsView(store: c.store, pane: .gorunum).padding(10), size: CGSize(width: 836, height: 900), to: dir.appendingPathComponent("ayar-gardirop.png"))
            c.store.settings.cubbyGiyinsin = true
            c.settingsOpen = false
            c.pickIntro = true
            render(OpenPanel(c: c, store: c.store), size: c.shapeSizeOpen(), to: dir.appendingPathComponent("yazi-al.png"))
            c.pickIntro = false
            for (i, step) in OnboardingFlow.Step.allCases.enumerated() {
                let card = OnboardingCoach(stage: .coaching(step, confirmed: false), store: c.store,
                                           agenda: c.agenda, location: c.location, focus: c.focus) { _ in }
                render(card, size: NSHostingView(rootView: card).fittingSize,
                       to: dir.appendingPathComponent("tanitim-\(i).png"))
            }
            NSApp.terminate(nil)
        }
        return true
    }

    private static func pick(_ c: NotchController, _ image: URL, _ dir: URL) async {
        let p = c.picker
        p.onReady = nil // önizlemede notch penceresi yok
        p.load(image)
        while p.pick?.reading == true { try? await Task.sleep(for: .milliseconds(200)) }
        let text = p.pick?.text ?? ""
        func shot(_ name: String) {
            render(ScreenPickPanel(picker: p, ai: p.ai, agenda: c.agenda) { _ in }.padding(10), size: CGSize(width: 776, height: 290), to: dir.appendingPathComponent("sec-\(name).png"))
        }
        shot("yazi")
        for (name, job) in [("isler", LocalAI.Job.tasks), ("ozet", .summarize), ("soru", .ask(Lang.isEnglish ? "Where is it?" : "Sınav nerede?")), ("yok", .ask(Lang.isEnglish ? "How much is parking?" : "Sınav kaç soru?"))] {
            let t = Date()
            p.ai.run(job, text: text, image: image)
            while p.ai.state == .thinking { try? await Task.sleep(for: .milliseconds(100)) }
            print(name, String(format: "%.1f sn", Date().timeIntervalSince(t)), p.ai.state)
            shot(name)
        }
        NSApp.terminate(nil)
    }

    /// Cubby'nin bütün hâlleri: üstte çentikteki boyu, altta büyütülmüş.
    private static func renderCubby(to url: URL) throws {
        let looks = [.idle, .happy, .sleep, .music, .focus].map { CubbyLook(mood: $0) }
            + CubbyOutfit.catalog.map { CubbyLook(mood: $0.outfit == .kulaklik ? .music : .idle, outfit: $0.outfit) }
        let columns = 9
        let scale: CGFloat = 2, cell = CGSize(width: 190, height: 170)
        guard let ctx = CGContext(data: nil, width: Int(cell.width * scale) * columns, height: Int(cell.height * scale) * ((looks.count + columns - 1) / columns),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        ctx.setFillColor(.black)
        ctx.fill(CGRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
        ctx.scaleBy(x: scale, y: scale)
        for (i, m) in looks.enumerated() {
            for (h, y) in [(CGFloat(28), CGFloat(134)), (110, 8)] {
                let v = CubbyLiveView(frame: NSRect(x: 0, y: 0, width: h * CubbyLive.aspect, height: h), animated: false)
                v.look = m
                v.layout()
                ctx.saveGState()
                ctx.translateBy(x: CGFloat(i % columns) * cell.width + (cell.width - v.bounds.width) / 2, y: CGFloat((looks.count - 1) / columns - i / columns) * cell.height + y)
                v.layer?.render(in: ctx)
                ctx.restoreGState()
            }
        }
        guard let img = ctx.makeImage(),
              let data = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
    }

    private static func render<V: View>(_ view: V, size: CGSize, to url: URL) {
        let root = view
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: size)
        let w = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.contentView = host
        w.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        w.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        w.orderOut(nil)
    }
}
