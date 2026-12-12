import AppKit

/// Tam görünümün dosya adı. Resimler Kaynak/maskot/tam içinde.
enum CubbyOutfit: String, CaseIterable {
    case noel, parti, uykusapkasi, kulaklik, bere, baret, tac, cadi, pervane, anten
    case laptop, buyutec, kahve, kitap, firca, kumanda, misir, kalem, zarf
    case semsiye, gozluk, top, kalp, balkabagi, bayrak, seker, fis
    case papyon, ay, hediye, mikrofon, dondurma, karpuz, roket

    case fes, samuray, astronot, kep, asci, korsan, kovboy, viking, cicektac
    case sovalye, dedektif, sihirbaz, itfaiye, kaptan, hasir, sombrero, silindir, tavsan
    case pompa, tost, karpuzkask, yumurta, koni, tencere, muz, gazete, yuva
    case kedi, kurbaga, ahtapot, unicorn, seytan, hale, bone, ampul, hamburger
    case cay, simit, durum, pizza, donut, kaset, gitar, davul, saksafon
    case olta, ucurtma, kaykay, basketbol, raket, dambil, boks, satranc, zar
    case fener, pasta, balon, konfeti, lale, yonca, nazar, kumsaati, calarsaat
    case telefon, kaktus, tavuk, lav, tuvaletkagidi, asa, kilic, robot, mikroskop
    case monokl, ucboyut, piksel, maske, snorkel, burun, gozbandi, sakal, kalpgozluk
    case oyunkulakligi, taraftar, vr, vuvuzela, duduk, kupa, parmak, joystick, megafon

    case hippisac, popsac, rocksac, yazma, afro, ninja, mumya, pilot, sporcusac, vampirsac, mohawk
    case rapcisapka, muhendis, kasket, cerrah, polis, uzayli, kavuk
    case zincir, bariskolye, stetoskop, kravat, civili, tuylu, yelek, madalya, pelerin
    case hippigozluk, altingozluk, yildizgozluk, palabiyik, ninegozluk
    case teyp, proje, tespih, anahtar
}

/// Öndeki uygulama ne işe yarıyor? Yalnız kimliğine ve mağaza türüne bakılır, içeriğine değil.
enum AppKind: Equatable {
    case code, research, design, game, video, write, read, mail, ai, none

    static func of(id: String, category: String?) -> AppKind {
        let id = id.lowercased()
        func has(_ l: String...) -> Bool { l.contains { id.contains($0) } }
        if has("com.openai.", "com.anthropic.", "com.google.antigravity", "perplexity") { return .ai }
        if has("com.apple.dt.xcode", "com.microsoft.vscode", "todesktop.230313mzl4w4u92", "com.apple.terminal", "iterm2", "ghostty", "dev.warp", "dev.zed", "jetbrains", "sublimetext", "com.google.android.studio") { return .code }
        if has("com.apple.safari", "com.google.chrome", "org.mozilla", "company.thebrowser", "com.brave", "com.microsoft.edgemac", "com.operasoftware", "com.vivaldi") { return .research }
        if has("com.apple.mail", "com.apple.mobilesms", "whatsapp", "telegram", "slack", "discord", "com.microsoft.outlook", "com.microsoft.teams") { return .mail }
        if has("figma", "com.adobe.photoshop", "com.adobe.illustrator", "blenderfoundation", "com.bohemiancoding.sketch", "pixelmator", "com.seriflabs", "com.canva") { return .design }
        if has("com.apple.tv", "videolan", "com.colliderli.iina", "quicktimeplayer", "netflix", "finalcut", "com.adobe.premiere", "davinci", "capcut") { return .video }
        if has("com.apple.ibooks", "com.apple.preview", "com.amazon.kindle", "com.adobe.reader", "com.apple.news") { return .read }
        if has("com.apple.notes", "com.apple.iwork.pages", "com.microsoft.word", "md.obsidian", "notion", "com.apple.textedit", "com.ulyssesapp", "net.ia.") { return .write }
        if has("valvesoftware", "com.epicgames", "com.roblox", "minecraft", "com.riotgames") { return .game }
        switch category?.replacingOccurrences(of: "public.app-category.", with: "") {
        case "developer-tools": return .code
        case "graphics-design", "photography": return .design
        case let c? where c == "games" || c.hasSuffix("-games"): return .game
        case "video", "entertainment": return .video
        case "books", "news", "reference", "education": return .read
        case "social-networking": return .mail
        default: return .none
        }
    }

    @MainActor static func of(_ app: NSRunningApplication?) -> AppKind {
        guard let app, let id = app.bundleIdentifier else { return .none }
        let category = app.bundleURL.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        return of(id: id, category: category)
    }
}

/// Takvimden gelen özel gün.
enum Feast: Equatable {
    case newYear, newYearEve, halloween, valentine, national, bayram, ramadan

    /// Diyanet'e göre [Ramazan başı, Ramazan Bayramı, Kurban Bayramı]; kaynak: Masa (MIT, Ömer Bayram).
    private static let diyanet = [
        2026: ["02-19", "03-20", "05-27"], 2027: ["02-08", "03-09", "05-16"],
        2028: ["01-28", "02-26", "05-05"], 2029: ["01-16", "02-14", "04-24"],
    ]

    static func on(_ date: Date, turkey: Bool, timeZone: TimeZone = .current) -> Feast? {
        var g = Calendar(identifier: .gregorian)
        g.timeZone = timeZone
        let c = g.dateComponents([.year, .month, .day], from: date)
        guard let m = c.month, let d = c.day else { return nil }
        if turkey {
            if [(4, 23), (5, 19), (8, 30), (10, 29)].contains(where: { $0 == (m, d) }) { return .national }
            if let y = c.year, let list = diyanet[y] {
                let start = g.startOfDay(for: date)
                let days = list.compactMap { key -> Int? in
                    let p = key.split(separator: "-").compactMap { Int($0) }
                    return g.date(from: DateComponents(year: y, month: p[0], day: p[1])).flatMap { g.dateComponents([.day], from: $0, to: start).day }
                }
                if (0..<3).contains(days[1]) || (0..<4).contains(days[2]) { return .bayram }
                if days[0] >= 0, days[1] < 0 { return .ramadan }
            } else {
                // shortcut: 2029 sonrası Ümmülkura, Diyanet'ten bir gün kayabilir; yeni liste çıkınca yukarı ekle.
                var h = Calendar(identifier: .islamicUmmAlQura)
                h.timeZone = timeZone
                let i = h.dateComponents([.month, .day], from: date)
                if let im = i.month, let id = i.day {
                    if (im == 10 && id <= 3) || (im == 12 && (10...13).contains(id)) { return .bayram }
                    if im == 9 { return .ramadan }
                }
            }
        }
        switch (m, d) {
        case (12, 31), (1, 1): return .newYearEve
        case (12, 10...30), (1, 2...3): return .newYear
        case (10, 25...31): return .halloween
        case (2, 14): return .valentine
        default: return nil
        }
    }
}

/// Cubby'nin o anki yüz ifadesi, gövde rengi ve tek kıyafeti.
struct CubbyLook: Hashable {
    let mood: MascotMood
    let outfit: CubbyOutfit?
    let skin: CubbySkin

    init(mood: MascotMood, outfit: CubbyOutfit? = nil, skin: CubbySkin = .mor) {
        self.mood = mood
        self.outfit = skin == .mor ? outfit : nil
        self.skin = skin
    }

    struct Context {
        var mood: MascotMood = .idle
        var skin: CubbySkin = .mor
        /// Kapalıysa Cubby hiç değişmez: hep `fixed` (boşsa sade hâli).
        var dressUp = true
        var fixed: CubbyOutfit?
        /// Saatte bir değişen sayı; kuralların boş bıraktığı yerde rastgele kıyafet seçer.
        var seed: Int?
        var app: AppKind = .none
        var feast: Feast?
        var birthday = false
        var goal = false
        var match = false
        var camera = false
        var mic = false
        var lowBattery = false
        var downloading = false
        var steamDownloading = false
        var agentWorking = false
        var hour = 12
        var temp: Double?
        var weatherCode: Int?
        var genre: String?
    }

    static func choose(_ c: Context) -> CubbyLook {
        let mood: MascotMood = c.dressUp ? c.mood : .idle
        let outfit = c.skin == .mor ? (c.dressUp ? automaticOutfit(c) : c.fixed) : nil
        return CubbyLook(mood: mood, outfit: outfit, skin: c.skin)
    }

    /// Öncelik sırası tek yerde: özel durum, etkinlik, takvim, iş, hava ve sürpriz.
    private static func automaticOutfit(_ c: Context) -> CubbyOutfit? {
        if c.birthday, c.feast == nil { return .parti }
        if c.mood == .sleep { return .uykusapkasi }
        if c.goal { return .kupa }
        if c.match {
            let fanOutfits: [CubbyOutfit] = [.top, .vuvuzela, .duduk, .parmak]
            return fanOutfits[Int(c.hour.magnitude % UInt(fanOutfits.count))]
        }

        // Tek günlük kutlamalar yapılan işin önüne geçer.
        switch c.feast {
        case .valentine: return .kalp
        case .national: return .bayrak
        case .bayram: return .seker
        default: break
        }

        if c.mood == .music { return CubbyPersona.forGenre(c.genre)?.outfit ?? .kulaklik }
        if c.app == .game { return c.hour % 2 == 0 ? .kumanda : .joystick }
        if c.mood == .happy { return c.feast == .newYear ? .noel : .parti }

        if c.lowBattery { return .fis }
        if c.camera { return .papyon }
        if c.mic { return .mikrofon }
        if c.steamDownloading { return .joystick }
        if c.downloading { return .roket }

        switch c.feast {
        case .newYear where (c.seed ?? 0) % 2 == 0: return .noel
        case .newYearEve: return .parti
        case .halloween: return .cadi
        case .ramadan where c.app == .none: return .fener
        default: break
        }

        switch c.app {
        case .code, .ai: return c.agentWorking ? .baret : (c.app == .ai ? .anten : .laptop)
        case .research: return .buyutec
        case .design: return .firca
        case .video: return c.mood == .idle ? .ucboyut : .misir
        case .write: return .kalem
        case .read: return .kitap
        case .mail: return .zarf
        case .game, .none: break
        }

        // WMO: 51–67 yağmur, 80–82 sağanak, 95 ve üstü fırtına.
        if let code = c.weatherCode, (51...67).contains(code) || (80...82).contains(code) || code >= 95 {
            return .semsiye
        }
        if let temp = c.temp {
            if temp <= 6 { return .bere }
            if temp >= 28, (8..<19).contains(c.hour) {
                return c.mood == .idle ? .gozluk : (c.hour % 2 == 0 ? .karpuz : .dondurma)
            }
        }
        if (6..<11).contains(c.hour) { return c.hour % 2 == 0 ? .kahve : .cay }

        guard let hourlySeed = c.seed, c.mood == .idle else { return nil }
        if hourlySeed % 3 == 0, c.feast == nil { return CubbyPersona.forHour(hourlySeed).outfit }
        let hash = hourlySeed &* 31 &+ hourlySeed / 24
        return surprises[Int(hash.magnitude % UInt(surprises.count))]
    }

    /// Bir işi ya da günü anlatan eşyalar rastgele çıkmaz, anlamı karışmasın.
    private static let meaningful: Set<CubbyOutfit> = [
        .noel, .parti, .uykusapkasi, .kulaklik, .bere, .baret, .cadi, .anten, .laptop, .buyutec, .firca, .kumanda, .misir, .kalem, .zarf, .kitap,
        .semsiye, .top, .kalp, .balkabagi, .bayrak, .seker, .fis, .papyon, .ay, .hediye, .mikrofon, .roket, .fener, .pasta, .gozluk, .ucboyut,
        .taraftar, .vuvuzela, .duduk, .kupa, .parmak, .oyunkulakligi, .joystick,
    ]

    private static let surprises = CubbyOutfit.allCases.filter { !meaningful.contains($0) }
}
