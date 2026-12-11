import AppKit
import NaturalLanguage
import SwiftUI
import Translation
import Vision

/// Ekrandan seç: bir bölgeyi çerçevele; yazısını kopyala, çevir ya da ara. Okuma Mac'in içinde yapılır.
@MainActor
final class ScreenPick: ObservableObject {
    struct Pick: Equatable {
        let url: URL
        let image: NSImage
        var text = ""
        var link: URL?
        var reading = true
    }

    @Published private(set) var pick: Pick?
    let ai = LocalAI()
    private var process: Process?
    nonisolated private static let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cubby-sec", isDirectory: true)
    var onReady: (() -> Void)?
    var onNeedsPermission: (() -> Void)?

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    @discardableResult static func requestPermission() -> Bool { CGRequestScreenCaptureAccess() }

    func start() {
        guard process == nil else { return }
        guard Self.hasPermission else {
            Self.requestPermission()
            onNeedsPermission?()
            return
        }
        let dir = Self.dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = dir.appendingPathComponent("Cubby \(f.string(from: Date())).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-i", "-x", url.path]
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.process = nil; self?.load(url) } }
        }
        do { try p.run(); process = p } catch { NSLog("Cubby: screencapture açılamadı: \(error)") }
    }

    /// Esc ile vazgeçilirse dosya oluşmaz.
    func load(_ url: URL) {
        guard let img = NSImage(contentsOf: url) else { return }
        close()
        pick = Pick(url: url, image: img)
        onReady?()
        Task.detached(priority: .userInitiated) {
            let (text, link) = Self.read(url)
            await MainActor.run {
                guard self.pick?.url == url else { return }
                self.pick?.text = text
                self.pick?.link = link
                self.pick?.reading = false
            }
        }
    }

    /// Rafa konmadıysa geçici resim silinir.
    func close(keepFile: Bool = false) {
        if let p = pick, !keepFile, p.url.path.hasPrefix(Self.dir.path) { try? FileManager.default.removeItem(at: p.url) }
        ai.reset()
        if pick != nil { pick = nil }
    }

    nonisolated static func read(_ url: URL) -> (String, URL?) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return ("", nil) }
        let text = VNRecognizeTextRequest(), code = VNDetectBarcodesRequest()
        text.recognitionLevel = .accurate
        text.recognitionLanguages = ["tr-TR", "en-US"]
        text.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage: cg).perform([text, code])
        // QR karelerini harf sanmasın: kodun üstüne düşen satırları at.
        let codes = (code.results ?? []).map(\.boundingBox)
        let lines = (text.results ?? []).filter { t in !codes.contains { $0.contains(CGPoint(x: t.boundingBox.midX, y: t.boundingBox.midY)) } }
            .compactMap { $0.topCandidates(1).first?.string }
        let link = (code.results ?? []).compactMap(\.payloadStringValue).compactMap(URL.init).first { ["http", "https"].contains($0.scheme?.lowercased()) }
        return (lines.joined(separator: "\n"), link)
    }

    nonisolated static func searchURL(_ text: String) -> URL? {
        var c = URLComponents(string: "https://www.google.com/search")
        c?.queryItems = [URLQueryItem(name: "q", value: String(text.replacingOccurrences(of: "\n", with: " ").prefix(400)))]
        return c?.url
    }

    /// Arayüz diline; yazı zaten o dildeyse kullanıcının sıradaki diline (yoksa İngilizceye).
    nonisolated static func target(for text: String) -> Locale.Language {
        let from = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
        if from != Lang.code { return Locale.Language(identifier: Lang.code) }
        let other = Locale.preferredLanguages.map { String($0.prefix(2)) }.first { $0 != from }
        return Locale.Language(identifier: other ?? "en")
    }
}

/// "Ekrandan yazı al"a ilk basışta: üç adımda ne olduğu.
struct PickIntro: View {
    let start: () -> Void
    private var allowed: Bool { ScreenPick.hasPermission }

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 5) {
                Text(L("Ekrandaki her yazıyı al")).font(.system(size: 17, weight: .bold, design: .rounded))
                Text(L("Seçilemeyen yazılar dahil: video, resim, PDF, uygulama içi.")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
            }
            HStack(alignment: .top, spacing: 10) {
                step("viewfinder", L("Çerçevele"), L("Fareyle yazının etrafına bir kutu çiz."))
                step("text.viewfinder", L("Cubby okusun"), L("Yazı birkaç saniyede burada belirir."))
                step("sparkles", L("İstediğini yap"), L("Kopyala, çevir, özetlet, içindeki tarihleri anımsatıcı yap."))
            }
            VStack(spacing: 7) {
                Button(action: start) {
                    Text(L("Dene")).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.black)
                        .padding(.horizontal, 26).padding(.vertical, 8).background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
                Text(allowed ? L("Sonra ⌃⌥S ile her yerden açarsın. Vazgeçmek için Esc.") : L("macOS ilk seferde Ekran Kaydı izni ister. İzni ver, Cubby'yi kapatıp aç."))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func step(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(Color(hex: "#7CC4FF")).frame(height: 26)
            Text(title).font(.system(size: 12.5, weight: .bold))
            Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 210)
    }
}

struct ScreenPickPanel: View {
    @ObservedObject var picker: ScreenPick
    @ObservedObject var ai: LocalAI
    let agenda: Agenda
    let toShelf: (URL) -> Void
    @State private var translated: String?
    @State private var translating = false
    @State private var failed = false
    @State private var copied = false
    @State private var request = 0
    @State private var question = ""

    var body: some View {
        if let p = picker.pick {
            HStack(spacing: 10) {
                Image(nsImage: p.image).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .frame(width: 230).frame(maxHeight: .infinity)
                    .onDrag { NSItemProvider(object: p.url as NSURL) }
                VStack(alignment: .leading, spacing: 8) {
                    Card {
                        ScrollView {
                            if ai.state != .idle { AIResult(ai: ai, agenda: agenda) } else {
                            Text(shownText(p)).font(.system(size: 12.5)).textSelection(.enabled)
                                .foregroundStyle(.white.opacity(p.text.isEmpty ? 0.45 : 0.9))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .scrollIndicators(.never)
                    }
                    if !p.reading { aiRow(p) }
                    HStack(spacing: 6) {
                        if !p.text.isEmpty {
                            LabeledChip(icon: copied ? "checkmark" : "doc.on.doc", title: copied ? L("Kopyalandı") : L("Kopyala"), active: copied) { copy(shownAnswer ?? translated ?? p.text) }
                            LabeledChip(icon: "character.bubble", title: translating ? L("Çevriliyor…") : (translated == nil ? L("Çevir") : L("Aslı")), active: translated != nil) {
                                ai.reset()
                                if translated != nil { translated = nil } else if !translating { failed = false; translating = true; request += 1 }
                            }
                            LabeledChip(icon: "magnifyingglass", title: L("Ara"), help: L("Google'da ara")) { if let u = ScreenPick.searchURL(p.text) { NSWorkspace.shared.open(u) } }
                        }
                        if let link = p.link {
                            LabeledChip(icon: "qrcode", title: link.host() ?? L("Aç"), help: link.absoluteString) { NSWorkspace.shared.open(link) }
                        }
                        LabeledChip(icon: "tray.and.arrow.down", title: L("Raf"), help: L("Rafa koy")) { toShelf(p.url) }
                        Spacer(minLength: 0)
                        CircleButton(icon: "xmark", help: L("Kapat")) { picker.close() }
                    }
                }
            }
            .modifier(Translate(text: p.text, request: request) { out in
                translating = false
                translated = out
                failed = out == nil
            })
            .onChange(of: p.url) { translated = nil; failed = false; translating = false }
        }
    }

    private var shownAnswer: String? { if case .answer(let s) = ai.state { s } else { nil } }

    /// Mac'in kendi yapay zekâsı. Desteklemeyen Mac'te hiç görünmez.
    @ViewBuilder private func aiRow(_ p: ScreenPick.Pick) -> some View {
        switch LocalAI.support {
        case .ready where !p.text.isEmpty || LocalAI.seesImages:
            HStack(spacing: 6) {
                LabeledChip(icon: "sparkles", title: p.text.isEmpty ? L("Bu ne?") : L("Özetle")) { ai.run(p.text.isEmpty ? .explain : .summarize, text: p.text, image: p.url) }
                if !p.text.isEmpty {
                    LabeledChip(icon: "lightbulb", title: L("Açıkla")) { ai.run(.explain, text: p.text, image: p.url) }
                    LabeledChip(icon: "checklist", title: L("İşleri çıkar"), help: L("Yazıdaki iş ve tarihleri bulur, Anımsatıcılar'a eklersin")) { ai.run(.tasks, text: p.text, image: p.url) }
                }
                TextField(L("Bununla ilgili sor…"), text: $question)
                    .textFieldStyle(.plain).font(.system(size: 11.5))
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .onSubmit {
                        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !q.isEmpty { ai.run(.ask(q), text: p.text, image: p.url); question = "" }
                    }
            }
        case .turnedOff:
            Text(L("Özetlemek ve soru sormak için Sistem Ayarları'ndan Apple Intelligence'ı aç.")).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
        default: EmptyView()
        }
    }

    private func shownText(_ p: ScreenPick.Pick) -> String {
        if p.reading { return L("Okunuyor… (ilk kullanımda yarım dakika sürebilir)") }
        if p.text.isEmpty { return L("Yazı bulunamadı. Resmi sürükleyebilir ya da rafa koyabilirsin.") }
        return failed ? L("Çevrilemedi: macOS bu dili indirmemiş olabilir (Sistem Ayarları > Genel > Dil ve Bölge > Çeviri Dilleri).") + "\n\n" + p.text : translated ?? p.text
    }

    private func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}

private struct AIResult: View {
    @ObservedObject var ai: LocalAI
    @ObservedObject var agenda: Agenda

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch ai.state {
            case .idle: EmptyView()
            case .thinking:
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Düşünüyor…")).foregroundStyle(.white.opacity(0.5)) }
            case .answer(let s): Text(LocalizedStringKey(s)).textSelection(.enabled)
            case .failed(let s): Text(s).foregroundStyle(Color(hex: "#FFB86B"))
            case .todos(let list):
                if list.isEmpty { Text(L("Yazıda iş ya da tarih yok.")).foregroundStyle(.white.opacity(0.5)) }
                ForEach(list) { t in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).lineLimit(2)
                            if let d = t.due { Text(Self.dueText(d)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)) }
                        }
                        Spacer(minLength: 4)
                        LabeledChip(icon: t.added ? "checkmark" : "plus", title: t.added ? L("Eklendi") : L("Ekle"), active: t.added) {
                            if !agenda.remindersAllowed { agenda.connectReminders() } else if !t.added, agenda.addTodo(t.title, due: t.due) { ai.markAdded(t) }
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                Text(L("Mac'in kendi yapay zekâsı · yanılabilir"))
                Button(L("Yazıya dön")) { ai.reset() }.buttonStyle(.plain).foregroundStyle(Color(hex: "#7CC4FF"))
            }
            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
        }
        .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.9))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func dueText(_ c: DateComponents) -> String {
        guard let d = Calendar.current.date(from: c) else { return "" }
        let f = DateFormatter()
        f.locale = trLocale
        f.setLocalizedDateFormatFromTemplate(c.hour == nil ? "dMMMMEEEE" : "dMMMMEEEEHHmm")
        return f.string(from: d)
    }
}

/// Apple'ın Mac içindeki çevirisi (macOS 15+).
private struct Translate: ViewModifier {
    let text: String
    let request: Int
    let done: (String?) -> Void

    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.modifier(Modern(text: text, request: request, done: done))
        } else {
            content.onChange(of: request) { done(nil) }
        }
    }

    @available(macOS 15, *)
    private struct Modern: ViewModifier {
        let text: String
        let request: Int
        let done: (String?) -> Void
        @State private var config: TranslationSession.Configuration?

        func body(content: Content) -> some View {
            content
                .onChange(of: request) {
                    let t = ScreenPick.target(for: text)
                    if config?.target == t { config?.invalidate() } else { config = .init(target: t) }
                }
                .translationTask(config) { session in
                    let out = try? await session.translate(text).targetText
                    await MainActor.run { done(out) }
                }
        }
    }
}
