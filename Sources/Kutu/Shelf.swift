import AppKit
import CoreImage
import CryptoKit
import UniformTypeIdentifiers

/// Dosya rafı: notch'a bırakılan dosyalar (dosyanın kendisi taşınmaz, yer imi tutulur).
@MainActor
final class Shelf: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id: UUID
        let url: URL
        var name: String { url.lastPathComponent }
    }

    @Published private(set) var items: [Item] = []
    /// Süren ya da biten dosya işleminin kısa durumu ("JPG yap…", "3 dosya hazır").
    @Published private(set) var status: String?
    @Published private(set) var busy = false
    /// Son işlemin çıkardığı dosyalar ("Yeni" rozeti ve otomatik seçim).
    @Published private(set) var results: [URL] = []
    private var statusWork: DispatchWorkItem?

    /// Dosya işlemini çalıştırır; çıkan dosyalar rafa düşer. Raf düğmeleri, sağ tık ve
    /// sürüklerken bırakılan hedefler hep buradan geçer.
    func perform(_ a: FileAction, on urls: [URL]) {
        guard !busy, !urls.isEmpty else { return }
        busy = true
        statusWork?.cancel()
        status = "\(a.title)…"
        Task {
            let r = await FileActionRunner.run(a, on: urls)
            await MainActor.run {
                if !r.files.isEmpty { self.add(r.files); self.results = r.files }
                self.status = r.message
                self.busy = false
                let w = DispatchWorkItem { [weak self] in
                    MainActor.assumeIsolated { if self?.busy == false { self?.status = nil } }
                }
                self.statusWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
            }
        }
    }

    private let key = "raf"

    init() {
        let saved = (UserDefaults.standard.array(forKey: key) as? [Data]) ?? []
        for data in saved {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale),
               FileManager.default.fileExists(atPath: url.path) {
                appendItem(url)
            }
        }
    }

    func add(_ urls: [URL]) {
        for url in urls where !items.contains(where: { $0.url == url }) {
            appendItem(url)
        }
        save()
    }

    private func appendItem(_ url: URL) { items.append(Item(id: UUID(), url: url)) }

    /// Raftan kaldırır; dosyaya dokunmaz.
    func remove(_ urls: [URL]) {
        items.removeAll { urls.contains($0.url) }
        save()
    }

    func airDrop(_ list: [URL]) {
        guard !list.isEmpty, let s = NSSharingService(named: .sendViaAirDrop) else { return }
        s.perform(withItems: list)
    }

    private func save() {
        guard !Store.previewOnly else { return }
        let data = items.compactMap { try? $0.url.bookmarkData() }
        UserDefaults.standard.set(data, forKey: key)
    }

    /// Sürükle-bırak ile gelen dosya adreslerini toplar.
    static func loadURLs(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url {
                    lock.lock(); urls.append(url); lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(urls) }
    }
}

/// Pano geçmişi (CopyClip gibi): Cubby kapansa da kalır, sabitlenen en üstte durur.
/// Şifre yöneticisi kopyaları ve şifre uygulamalarından gelenler hiç kaydedilmez.
@MainActor
final class ClipboardHistory: ObservableObject {
    struct Entry: Identifiable, Equatable, Codable {
        var id = UUID()
        /// Yazı; resimde Mac içinde okunan yazı (aramada bulunsun diye).
        var text: String
        var date: Date
        let app: String?
        var pinned = false
        /// Kopyalanan resim (uygulama klasöründe PNG).
        var image: String?
        var hash: String?
        var rtf: Data?

        var isImage: Bool { image != nil }
    }

    @Published private(set) var entries: [Entry] = []
    private var enabled: Bool
    private var persistent: Bool
    private var limit: Int

    private var lastCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var protectedSecrets: Set<SHA256.Digest> = []
    private let files: ClipboardFiles
    private let captureQueue = DispatchQueue(label: "Cubby.pano-resim", qos: .utility)
    private var captureRevision = 0
    private var storageRevision = 0
    private var queuedBytes = 0
    private var queuedCaptures = 0
    private var images: [String: ClipboardPNG] = [:]
    private static let memoryLimit = 32 * 1024 * 1024
    private static let imageLimit = 8 * 1024 * 1024

    /// Bu türleri taşıyan kopyalar kaydedilmez (şifre yöneticileri işaretler).
    private static let secretTypes: Set<String> = [
        "org.nspasteboard.ConcealedType",
        "org.nspasteboard.TransientType",
        "org.nspasteboard.AutoGeneratedType",
        "com.agilebits.onepassword",
    ]

    /// Bu uygulamalar öndeyken yapılan kopyalar tutulmaz.
    private static let secretApps: Set<String> = [
        "com.apple.keychainaccess", "com.apple.Passwords", "com.1password.1password", "com.agilebits.onepassword7",
        "com.bitwarden.desktop", "org.keepassxc.keepassxc", "com.lastpass.LastPass", "com.dashlane.dashlanephonefinal",
    ]

    init(settings: Settings) {
        enabled = settings.panoGecmisi
        persistent = settings.panoKalici
        limit = settings.panoSinir
        let dir = Migration.dataDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        files = ClipboardFiles(root: dir, persistent: persistent)
        let stored = (try? Data(contentsOf: files.index)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) }
        if let stored { entries = stored.filter { $0.image.flatMap(files.existingURL) != nil || !$0.isImage } }
        let names = Set(entries.compactMap(\.image))
        files.register(names)
        if !persistent {
            moveImagesToMemory()
            files.clean(keeping: [], removeIndex: true)
        } else if stored != nil || !FileManager.default.fileExists(atPath: files.index.path) {
            files.clean(keeping: names, removeIndex: false)
        }
        trim()
        if let stored, entries != stored { save() }
        let ws = NSWorkspace.shared.notificationCenter
        for (name, sleeping) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.sessionDidResignActiveNotification, true),
                                 (NSWorkspace.screensDidWakeNotification, false), (NSWorkspace.sessionDidBecomeActiveNotification, false)] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.asleep = sleeping
                    if !sleeping { self?.poll() }
                    self?.schedule()
                }
            }
        }
        schedule()
    }

    func configure(_ settings: Settings) {
        if enabled != settings.panoGecmisi {
            enabled = settings.panoGecmisi
            captureRevision += 1
            lastCount = NSPasteboard.general.changeCount
            schedule()
        }
        if persistent != settings.panoKalici {
            persistent = settings.panoKalici
            storageRevision += 1
            files.setPersistent(persistent)
            if persistent {
                for (name, image) in images { write(image, named: name) }
            } else {
                moveImagesToMemory()
                files.clean(keeping: [], removeIndex: true)
            }
            save()
        }
        if limit != settings.panoSinir {
            limit = settings.panoSinir
            trim()
            save()
        }
    }

    private var asleep = false

    /// macOS'ta pano değişince haber veren bir olay yok; bakmak zorundayız. Ama akıllıca:
    /// sen Mac'i kullanırken sık, boştayken seyrek, ekran uyurken hiç.
    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard enabled, !asleep else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let interval: TimeInterval = idle > 20 ? 3 : (ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.2 : 0.6)
        let t = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.poll()
                self?.schedule()
            }
        }
        t.tolerance = interval * 0.25
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Panel açılınca beklemeden bak: az önce kopyaladığın hemen listede olsun.
    func checkNow() {
        guard enabled else { return }
        // Fare notch'taysa ekran kesin uyanık: "uyandı" haberi kaçtıysa takibi yeniden başlat.
        if asleep || timer == nil { asleep = false; schedule() }
        poll()
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastCount else { return }
        lastCount = pb.changeCount
        guard enabled else { return }
        let front = NSWorkspace.shared.frontmostApplication
        if let id = front?.bundleIdentifier, Self.secretApps.contains(id) { return }
        let types = Set((pb.types ?? []).map(\.rawValue))
        guard types.isDisjoint(with: Self.secretTypes) else { return }
        guard let s = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            captureImage(pb, app: front?.localizedName)
            return
        }
        guard protectedSecrets.isEmpty || !protectedSecrets.contains(SHA256.hash(data: Data(s.utf8))) else { return }
        let text = String(s.prefix(20_000))
        let rtf = s.count <= 20_000 ? pb.data(forType: .rtf).flatMap { $0.count <= 128_000 ? $0 : nil } : nil
        let app = front?.localizedName, date = Date()
        if queuedCaptures == 0 {
            captureText(text, app: app, date: date, rtf: rtf)
        } else {
            queuedCaptures += 1
            let revision = captureRevision
            captureQueue.async { [weak self] in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.queuedCaptures -= 1
                    guard self.captureRevision == revision else { return }
                    self.captureText(text, app: app, date: date, rtf: rtf)
                }
            }
        }
    }

    private func captureText(_ text: String, app: String?, date: Date, rtf: Data?) {
        guard protectedSecrets.isEmpty || !protectedSecrets.contains(SHA256.hash(data: Data(text.utf8))) else { return }
        let wasPinned = entries.first { !$0.isImage && $0.text == text }?.pinned ?? false
        entries.removeAll { !$0.isImage && $0.text == text }
        insert(Entry(text: text, date: date, app: app, pinned: wasPinned, rtf: rtf))
    }

    /// Tarayıcıdan anahtarı kopyalayan kişinin pano geçmişinde bu kopya kalmasın.
    func protectSecret(_ secret: String) {
        guard protectedSecrets.insert(SHA256.hash(data: Data(secret.utf8))).inserted,
              entries.contains(where: { !$0.isImage && $0.text == secret }) else { return }
        entries.removeAll { !$0.isImage && $0.text == secret }
        save()
    }

    /// Sabitler en üstte, sonra en yeniler.
    private func insert(_ entry: Entry) {
        let index = entry.pinned ? 0 : entries.prefix(while: \.pinned).count
        entries.insert(entry, at: index)
        trim()
        save()
    }

    private func trim() {
        let keep = max(max(10, limit), entries.prefix(while: \.pinned).count)
        discard(Array(entries.dropFirst(keep)))
        if !persistent { trimMemory() }
    }

    private func trimMemory() {
        var room = Self.memoryLimit
        let overflow = entries.filter { entry in
            guard let name = entry.image, let image = images[name] else { return false }
            guard image.data.count <= Self.imageLimit, image.memoryCost <= room else { return true }
            room -= image.memoryCost
            return false
        }
        discard(overflow)
    }

    private func moveImagesToMemory() {
        var room = Self.memoryLimit
        var overflow: [Entry] = []
        for entry in entries {
            guard let name = entry.image else { continue }
            if images[name] == nil, let url = files.existingURL(for: name),
               let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
               size <= min(room, Self.imageLimit),
               let data = try? Data(contentsOf: url) {
                images[name] = ClipboardPNG(data)
            }
            guard let image = images[name], image.data.count <= Self.imageLimit, image.memoryCost <= room else {
                overflow.append(entry)
                continue
            }
            room -= image.memoryCost
        }
        discard(overflow)
    }

    private func discard(_ removed: [Entry]) {
        guard !removed.isEmpty else { return }
        let ids = Set(removed.map(\.id))
        entries.removeAll { ids.contains($0.id) }
        let names = removed.compactMap(\.image)
        for name in names { images[name] = nil }
        files.remove(names)
    }

    /// Pano verisini al, PNG dönüşümünü ve tanımayı sırayla arka planda çalıştır.
    private func captureImage(_ pb: NSPasteboard, app: String?) {
        guard pb.availableType(from: [.fileURL]) == nil,
              let data = pb.data(forType: .png) ?? pb.data(forType: .tiff),
              !data.isEmpty, data.count <= 96 * 1024 * 1024 - queuedBytes else { return }
        queuedBytes += data.count
        queuedCaptures += 1
        let date = Date(), revision = captureRevision
        captureQueue.async { [weak self] in
            let result = ClipboardPNG.encode(data)
            DispatchQueue.main.async {
                guard let self else { return }
                self.queuedBytes -= data.count
                self.queuedCaptures -= 1
                guard self.captureRevision == revision, let result else { return }
                self.insertImage(result.image, hash: result.hash, text: result.text, app: app, date: date)
            }
        }
    }

    private func insertImage(_ image: ClipboardPNG, hash: String, text: String, app: String?, date: Date) {
        if let index = entries.firstIndex(where: { $0.hash == hash }) {
            var entry = entries.remove(at: index)
            entry.date = date
            insert(entry)
            return
        }
        guard persistent || image.data.count <= Self.imageLimit else { return }
        var entry = Entry(text: text, date: date, app: app, hash: hash)
        let name = entry.id.uuidString + ".png"
        entry.image = name
        images[name] = image
        if persistent { write(image, named: name) }
        insert(entry)
    }

    private func write(_ image: ClipboardPNG, named name: String) {
        let revision = storageRevision
        files.write(image.data, named: name) { [weak self] written in
            guard let self, self.storageRevision == revision else { return }
            if written {
                self.images[name] = nil
                self.objectWillChange.send()
            } else {
                self.trimMemory()
            }
        }
    }

    func imageURL(_ entry: Entry) -> URL? { persistent ? entry.image.flatMap(files.url) : nil }
    func imagePreview(_ entry: Entry) -> CGImage? { entry.image.flatMap { images[$0]?.preview } }

    @discardableResult
    func copy(_ original: Entry, plain: Bool = false) -> Bool {
        guard var entry = entries.first(where: { $0.id == original.id }) else { return false }
        let pb = NSPasteboard.general
        if let name = entry.image {
            guard let data = images[name]?.data ?? files.existingURL(for: name).flatMap({ try? Data(contentsOf: $0) }), !plain else { return false }
            pb.clearContents()
            guard pb.setData(data, forType: .png) else { return false }
        } else {
            pb.clearContents()
            guard pb.setString(entry.text, forType: .string) else { return false }
            if !plain, let rtf = entry.rtf { pb.setData(rtf, forType: .rtf) }
        }
        lastCount = pb.changeCount
        entries.removeAll { $0.id == entry.id }
        entry.date = Date()
        insert(entry)
        return true
    }

    func togglePin(_ e: Entry) {
        guard let i = entries.firstIndex(where: { $0.id == e.id }) else { return }
        var x = entries.remove(at: i)
        x.pinned.toggle()
        insert(x)
    }

    func remove(_ e: Entry) {
        discard(entries.filter { $0.id == e.id })
        save()
    }

    /// Sabitlenenler kalır.
    func clear() {
        captureRevision += 1
        discard(entries.filter { !$0.pinned })
        save()
    }

    private func save() {
        if persistent { files.save(entries) }
    }
}

/// Panodaki bir kopyayla tek tıklık işlemler (araştırma: "pano aksiyonları" Spotlight'tan farkımız).
enum ClipAction: String, CaseIterable, Identifiable {
    case openLink, prettyJSON, makeQR, remind, toNote
    var id: String { rawValue }

    var title: String {
        switch self {
        case .openLink: return L("Bağlantıyı aç")
        case .prettyJSON: return L("JSON'u biçimle")
        case .makeQR: return L("QR yap")
        case .remind: return L("Anımsatıcı yap")
        case .toNote: return L("Nota ekle")
        }
    }

    var icon: String {
        switch self {
        case .openLink: return "safari"
        case .prettyJSON: return "curlybraces"
        case .makeQR: return "qrcode"
        case .remind: return "checklist"
        case .toNote: return "note.text.badge.plus"
        }
    }

    static func url(in text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.contains(" "), !t.contains("\n"), let u = URL(string: t), let s = u.scheme, ["http", "https", "mailto"].contains(s.lowercased()) else { return nil }
        return u
    }

    static func available(for e: ClipboardHistory.Entry) -> [ClipAction] {
        guard !e.isImage else { return [] }
        var a: [ClipAction] = []
        if url(in: e.text) != nil { a.append(.openLink) }
        if let d = e.text.data(using: .utf8), (try? JSONSerialization.jsonObject(with: d)) != nil, e.text.count > 2 { a.append(.prettyJSON) }
        if e.text.count < 1200 { a.append(.makeQR) }
        a += [.remind, .toNote]
        return a
    }

    static func prettyJSON(_ text: String) -> String? {
        guard let d = text.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d),
              let p = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        return String(data: p, encoding: .utf8)
    }

    static func qrImage(_ text: String) -> NSImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(text.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)) else { return nil }
        let rep = NSCIImageRep(ciImage: out)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}
