import AppKit
import SwiftUI

struct Script: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var body: String
    var updated = Date()

    static var welcome: Script { Lang.isEnglish ? english : turkish }

    private static let turkish = Script(title: "Hoş geldin", body: """
        Merhaba! Bu metin çentiğin hemen altında, kameranın dibinde akıyor. \
        Böylece okurken gözlerin karşındakinden ayrılmıyor.

        Fareyi çentiğin üstüne getirince metin durur. Yukarı ve aşağı oklarla \
        geri ya da ileri gidebilirsin. Boşluk tuşu duraklatır, Esc kapatır.

        Sesle takip açıksa metin sabit hızla değil, senin konuşmana göre kayar. \
        Sen durunca o da durur. Tanıma Mac'in içinde yapılır, hiçbir şey dışarı gitmez.

        Metin akarken ekran paylaşımında ve kayıtta bu panel görünmez. Karşı taraf sadece seni görür.
        """)

    private static let english = Script(title: "Welcome", body: """
        Hi! This script scrolls right below the notch, next to the camera, so your eyes stay on the person you're talking to.

        Move the pointer over the notch to stop it. Up and down arrows go back and forward, space pauses, Esc closes.

        With voice follow on, the script moves at your speaking pace and waits when you do. Speech is recognized on your Mac.

        While it runs, the panel is hidden from screen sharing and recordings.
        """)
}

struct Settings: Codable, Equatable {
    var hiz: Double = 42                 // piksel / saniye
    var yaziBoyu: Double = 22
    var panelGenislik: Double = 460
    var panelYukseklik: Double = 118
    var yaziRengi = "#FFFFFF"
    var paylasimdaGizle = true
    var sesParilti = true
    var parlamaRengi = "#7CC4FF"
    var sesleTakip = false
    var dil = "otomatik"
    var geriSayim = 3
    var acilma = "uzerine"          // "uzerine" | "tik"
    var panoGecmisi = true
    var kedi = true
    var cubbyYeriSabit = true
    var cubbyGiyinsin = true       // true: moduna göre değişir, false: hep cubbySabit
    var panelSusu = "oto"          // oto | kapali | PanelDecor
    private var cubbySabit: [String] = []  // Eski ayar dosyalarının anahtarı.
    var cubbyRenk = "mor"
    var muzikTuruGiysi = true
    var sehir = ""
    var konumdanHava = true
    var takimlar = Matches.presets.map(\.id)
    var macUyari = true
    var skorGizle = false
    var sahne = "bogaz"
    var tema = "siyah"              // siyah | cam
    var panoKalici = true
    var panoSinir = 100
    // Kapalı çentikte neler görünsün (kapalıysa hiç çalışmaz, yer kaplamaz).
    var kapaliMuzik = true
    var gorusmedeDuraklat = false
    var sozSeridi = false
    var muzikCizgisi = MusicEdgeMode.ilerleme
    var kapaliToplanti = true
    var kapaliOdak = true
    var kapaliPil = true
    var kapaliInternet = true
    var kapaliMac = true
    var kapaliGizlilik = true
    var pencereHizala = false
    var piyasaSekmesi = false
    var piyasaKalemleri = ["USD", "EUR", "GRA", "XU100", "DBITCOIN"]
    var hisseler: [String] = []
    var sarkiAdiGoster = true
    var kapaliHava = true
    var kapaliAjan = true
    var claudeIzin = false
    var kapaliIndirme = true
    var steamIndirme = true
    var konfeti = true
    var selam = true
    var radyo = true
    var sesParlaklik = false        // izin ister, kullanıcı açar
    var gozMolasi = false
    var gizliSekmeler: [String] = []
    var cubbyyeSoyle = true
    var kapaliSayac = true
    var dunyaSaati = true
    var dunyaSaatSehirleri: [String] = []
    var yakalamaTakvimi = ""
    var yakalamaAnimsaticiListesi = ""
    var arayuzDili = "sistem"       // sistem | tr | en

    var cubbyOutfit: CubbyOutfit? {
        get { cubbySabit.lazy.compactMap(CubbyOutfit.init(rawValue:)).first }
        set { cubbySabit = newValue.map { [$0.rawValue] } ?? [] }
    }

    var cubbySkin: CubbySkin { CubbySkin(rawValue: cubbyRenk) ?? .mor }
}

struct Countdown: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var date: Date

    var daysLeft: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
    }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var scripts: [Script] { didSet { scheduleSave() } }
    @Published var selectedID: UUID? {
        didSet { UserDefaults.standard.set(selectedID?.uuidString, forKey: "secili") }
    }
    @Published var settings: Settings {
        didSet {
            Lang.setting = settings.arayuzDili
            guard !Store.previewOnly else { return }
            if let d = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(d, forKey: "ayarlar")
            }
        }
    }

    @Published var countdowns: [Countdown] = {
        guard let d = UserDefaults.standard.data(forKey: "sayaclar"),
              let l = try? JSONDecoder().decode([Countdown].self, from: d) else { return [] }
        return l
    }() {
        didSet {
            if let d = try? JSONEncoder().encode(countdowns) { UserDefaults.standard.set(d, forKey: "sayaclar") }
        }
    }

    /// Bugünden sonraki (bugün dahil) sayaçlar, yakından uzağa.
    var upcomingCountdowns: [Countdown] {
        countdowns.filter { $0.daysLeft >= 0 }.sorted { $0.date < $1.date }
    }

    @Published var note: String = UserDefaults.standard.string(forKey: "hizliNot") ?? "" {
        didSet { UserDefaults.standard.set(note, forKey: "hizliNot") }
    }

    private let fileURL: URL
    private var saveWork: DispatchWorkItem?

    init() {
        let dir = Migration.dataDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("metinler.json")

        var loaded = Store.loadSettings()
        // Geliştirme: ekran görüntüsünde paneli görmek için (kaydedilmez).
        if CommandLine.arguments.contains("--test-gorunur") { loaded.paylasimdaGizle = false }
        if CommandLine.arguments.contains("--test-sessiz") { loaded.sesParilti = false; loaded.sesleTakip = false }
        settings = loaded
        Lang.setting = loaded.arayuzDili
        if loaded.tema == "sahne" { loaded.tema = "siyah"; settings = loaded }

        if let d = try? Data(contentsOf: fileURL),
           let list = try? JSONDecoder().decode([Script].self, from: d), !list.isEmpty {
            scripts = list
        } else {
            scripts = [Script.welcome]
        }

        let saved = UserDefaults.standard.string(forKey: "secili").flatMap(UUID.init(uuidString:))
        selectedID = scripts.contains { $0.id == saved } ? saved : scripts.first?.id
    }

    /// Yeni ayar alanı eklendiğinde eski kayıt bozulmasın diye varsayılanların üstüne birleştirir.
    private static func loadSettings() -> Settings {
        mergedSettings(from: UserDefaults.standard.data(forKey: "ayarlar"))
    }

    nonisolated static func mergedSettings(from stored: Data?) -> Settings {
        var defaults = Settings()
        guard let stored else {
            defaults.takimlar = []
            defaults.gizliSekmeler = [PanelTab.prompter.rawValue]
            return defaults
        }
        guard
              let storedDict = try? JSONSerialization.jsonObject(with: stored) as? [String: Any],
              let baseData = try? JSONEncoder().encode(defaults),
              var base = try? JSONSerialization.jsonObject(with: baseData) as? [String: Any]
        else { return defaults }
        base.merge(storedDict) { _, new in new }
        // 10 Ara 2026: skor kaynağı değişti, eski takım numaraları yeni adlara çevrilir.
        if let old = base["takimlar"] as? [String] {
            let map = ["432": "galatasaray", "436": "fenerbahce", "1895": "besiktas-jk", "997": "trabzonspor", "465": "turkiye"]
            base["takimlar"] = old.map { map[$0] ?? $0 }
        }
        guard let merged = try? JSONSerialization.data(withJSONObject: base),
              let s = try? JSONDecoder().decode(Settings.self, from: merged)
        else { return defaults }
        return s
    }

    var selected: Script? { scripts.first { $0.id == selectedID } }

    func updateSelected(_ change: (inout Script) -> Void) {
        guard let i = scripts.firstIndex(where: { $0.id == selectedID }) else { return }
        var s = scripts[i]
        change(&s)
        s.updated = Date()
        scripts[i] = s
    }

    func newScript(title: String = "Yeni metin", body: String = "") {
        let s = Script(title: title, body: body)
        scripts.insert(s, at: 0)
        selectedID = s.id
    }

    func delete(_ id: UUID) {
        scripts.removeAll { $0.id == id }
        if scripts.isEmpty { scripts = [Script(title: "Yeni metin", body: "")] }
        if selected == nil { selectedID = scripts.first?.id }
    }

    func duplicate(_ id: UUID) {
        guard let s = scripts.first(where: { $0.id == id }) else { return }
        newScript(title: s.title + " (kopya)", body: s.body)
    }

    /// `--onizle` ekran dışı çizim örnek veri kurar; kullanıcının gerçek ayarlarına ve dosyalarına yazmasın.
    nonisolated static let previewOnly = CommandLine.arguments.contains("--onizle")

    private func scheduleSave() {
        guard !Store.previewOnly else { return }
        saveWork?.cancel()
        let snapshot = scripts
        let url = fileURL
        let work = DispatchWorkItem {
            if let d = try? JSONEncoder().encode(snapshot) {
                try? d.write(to: url, options: .atomic)
            }
        }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        if let d = try? JSONEncoder().encode(scripts) {
            try? d.write(to: fileURL, options: .atomic)
        }
    }
}

// MARK: - Renk yardımcıları

extension Color {
    init(hex: String) {
        self.init(nsColor: NSColor(hex: hex))
    }

    var hex: String {
        NSColor(self).hex
    }
}

extension NSColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r, g, b: CGFloat
        if s.count == 6 {
            r = CGFloat((v >> 16) & 0xFF) / 255
            g = CGFloat((v >> 8) & 0xFF) / 255
            b = CGFloat(v & 0xFF) / 255
        } else {
            r = 1; g = 1; b = 1
        }
        self.init(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    var hex: String {
        guard let c = usingColorSpace(.sRGB) else { return "#FFFFFF" }
        let r = Int(round(c.redComponent * 255)), g = Int(round(c.greenComponent * 255)), b = Int(round(c.blueComponent * 255))
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }
}
