import AppKit

/// Cubby'nin takıp tuttuğu eşyalar. Resimler Kaynak/maskot/esya içinde.
enum CubbyItem: String, CaseIterable {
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

    enum Motion { case still, type, sweep, wiggle, hop, sway, pulse }

    /// Merkez (x gövde eni, y gövde boyu: 0 alt, 1 tepe), genişlik gövde enine göre, açı derece.
    var place: (x: CGFloat, y: CGFloat, width: CGFloat, angle: CGFloat) {
        switch self {
        case .noel, .uykusapkasi: (0.53, 1.0, 0.56, -6)
        case .parti: (0.5, 1.17, 0.34, -8)
        case .kulaklik, .oyunkulakligi: (0.5, 0.60, 1.04, 0)
        case .bere, .taraftar: (0.5, 1.06, 0.56, 0)
        case .baret: (0.5, 1.0, 0.6, -4)
        case .tac: (0.5, 1.08, 0.4, -6)
        case .cadi: (0.5, 1.16, 0.6, -6)
        case .pervane: (0.5, 1.06, 0.5, -4)
        case .anten: (0.5, 1.0, 0.5, 0)
        case .laptop: (0.49, 0.23, 0.4, 0)
        case .kitap: (0.49, 0.24, 0.38, 0)
        case .kumanda: (0.49, 0.2, 0.4, 0)
        case .buyutec: (0.86, 0.42, 0.42, 0)
        case .kahve: (0.88, 0.4, 0.36, 0)
        case .firca, .kalem: (0.9, 0.45, 0.36, 0)
        case .misir: (0.88, 0.36, 0.38, 0)
        case .zarf: (0.86, 0.28, 0.42, 8)
        case .semsiye: (0.86, 0.98, 0.66, -8)
        case .gozluk: (0.487, 0.54, 0.66, 0)
        case .top: (0.88, 0.28, 0.36, 0)
        case .kalp: (0.88, 0.36, 0.38, 10)
        case .balkabagi: (0.88, 0.3, 0.4, 0)
        case .bayrak: (0.95, 0.62, 0.42, 4)
        case .seker: (0.86, 0.26, 0.44, -14)
        case .fis: (0.9, 0.36, 0.32, 12)
        case .palabiyik: (0.487, 0.30, 0.42, 0)
        case .ay: (1.0, 0.98, 0.28, 0)
        case .hediye: (0.88, 0.33, 0.38, 0)
        case .mikrofon: (0.84, 0.36, 0.34, -10)
        case .dondurma: (0.9, 0.42, 0.28, 10)
        case .karpuz: (0.86, 0.24, 0.42, -8)
        case .roket: (0.95, 0.62, 0.38, 0)
        // Başı saranlar gövdeyi çevreler, gözler önde kalır.
        case .hippisac: wrapped(opening: 0.67)
        case .popsac: wrapped(opening: 0.70)
        case .rocksac, .pilot, .sporcusac: wrapped(opening: 0.73)
        case .yazma: wrapped(opening: 0.47)
        case .afro, .vampirsac: wrapped(opening: 0.79)
        case .ninja: wrapped(opening: 0.53)
        case .mumya: wrapped(opening: 0.59)
        case .mohawk: wrapped(opening: 0.80)
        case .rapcisapka, .muhendis, .kasket, .cerrah, .polis, .uzayli, .kavuk: seated(0.62, at: 0.80)
        case .astronot: (0.49, 0.6, 1.0, 0)
        case .sovalye: (0.49, 0.86, 0.95, 0)
        case .samuray: seated(0.72, at: 0.66)
        case .hale: (0.5, 1.2, 0.5, -6)
        case .pompa, .koni, .sihirbaz, .unicorn, .ampul: seated(0.34, at: 0.86)
        case .sombrero, .hasir, .kovboy, .korsan: seated(0.72, at: 0.8)
        case .monokl: (0.57, 0.43, 0.58, 0)
        case .burun: (0.487, 0.33, 0.17, 0)
        case .sakal: (0.487, 0.24, 0.46, 0)
        case .gozbandi: (0.62, 0.56, 0.6, 0)
        case .snorkel: (0.53, 0.58, 0.78, 0)
        default:
            switch slot {
            case .head: seated(0.52, at: 0.8)
            case .face: (0.487, 0.54, 0.66, 0)
            case .neck: neckPlacement
            case .hand: held
            }
        }
    }

    private var tall: CGFloat { CubbyItems.ratio(self) * CubbyLive.aspect }

    /// Alt kenarı verilen yükseklikte duran şapka.
    private func seated(_ width: CGFloat, at bottom: CGFloat) -> (x: CGFloat, y: CGFloat, width: CGFloat, angle: CGFloat) {
        (0.5, bottom + width * tall / 2, width, -4)
    }

    /// Açıklığın merkezi, resmin üst kenarından itibaren ölçülür.
    private func wrapped(opening: CGFloat) -> (x: CGFloat, y: CGFloat, width: CGFloat, angle: CGFloat) {
        (0.485, 0.52 + (opening - 0.5) * tall, 1, 0)
    }

    private var neckPlacement: (x: CGFloat, y: CGFloat, width: CGFloat, angle: CGFloat) {
        let w = min(0.62, 0.38 / tall)
        return (0.487, 0.34 - w * tall / 2, w, 0)
    }

    /// Sağ elde, yere basar; uzun eşya gövdeyi ezmesin diye boyu sınırlı.
    private var held: (x: CGFloat, y: CGFloat, width: CGFloat, angle: CGFloat) {
        let w = min(0.4, 0.82 / tall)
        return (0.88, 0.02 + w * tall / 2, w, 0)
    }

    /// Kulaklık ve anten gözleri kapatmasın.
    var behindEyes: Bool {
        switch self {
        case .kulaklik, .oyunkulakligi, .anten, .astronot, .sovalye, .samuray,
             .hippisac, .popsac, .rocksac, .yazma, .afro, .ninja, .mumya, .pilot, .sporcusac, .vampirsac, .mohawk:
            true
        default:
            false
        }
    }

    var opacity: Float { self == .ninegozluk || self == .hippigozluk ? 0.55 : 1 }

    var motion: Motion {
        switch self {
        case .laptop, .kumanda: .type
        case .buyutec, .roket: .sweep
        case .firca, .kalem, .mikrofon, .bayrak, .vuvuzela, .parmak, .megafon, .joystick: .wiggle
        case .misir, .top, .hediye, .balkabagi, .kupa: .hop
        case .semsiye, .ay, .anten, .seker: .sway
        case .kalp, .fis, .ampul, .fener: .pulse
        case .gitar, .davul, .saksafon, .boks, .asa, .kilic, .raket, .tavuk: .wiggle
        case .basketbol, .zar, .konfeti, .robot, .calarsaat: .hop
        case .balon, .ucurtma, .olta, .yonca, .nazar, .lale, .hale: .sway
        default: .still
        }
    }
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

/// Cubby'nin o anki hâli: yüzü, eşyaları ve gövde rengi.
struct CubbyLook: Hashable {
    let mood: MascotMood
    let items: [CubbyItem]
    let skin: CubbySkin

    init(mood: MascotMood, items: [CubbyItem] = [], skin: CubbySkin = .mor) {
        self.mood = mood
        var slots = Set<CubbySlot>()
        self.items = items.filter { slots.insert($0.slot).inserted }
        self.skin = skin
    }

    /// Şapka ve eldeki eşyaya yer açarken gövdeyi alta oturtur.
    func bodyRect(in bounds: CGRect, headroom: CGFloat = 1.08, sideRoom: CGFloat = 1.12) -> CGRect {
        var left: CGFloat = 0
        var right: CGFloat = 1
        var top: CGFloat = 1
        for item in items {
            let p = item.place
            let half = p.width / 2
            left = min(left, p.x - half)
            right = max(right, p.x + half)
            top = max(top, p.y + half * CubbyItems.ratio(item) * CubbyLive.aspect)
        }
        let scale = min(1, headroom / top, sideRoom / (right - left))
        let width = bounds.width * scale
        return CGRect(x: bounds.midX - width * (left + right) / 2, y: bounds.minY,
                      width: width, height: bounds.height * scale)
    }

    struct Context {
        var mood: MascotMood = .idle
        var skin: CubbySkin = .mor
        /// Kapalıysa Cubby hiç değişmez: hep `fixed` (boşsa sade hâli).
        var dressUp = true
        var fixed: [CubbyItem] = []
        /// Saatte bir değişen sayı; kuralların boş bıraktığı yeri rastgele eşya doldurur.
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
        var agentWorking = false
        var hour = 12
        var temp: Double?
        var weatherCode: Int?
        var genre: String?
    }

    static func choose(_ c: Context) -> CubbyLook {
        guard c.dressUp else { return CubbyLook(mood: .idle, items: c.fixed, skin: c.skin) }
        if c.birthday, c.feast == nil { return CubbyLook(mood: c.mood, items: [.parti, .pasta], skin: c.skin) }
        if c.mood == .sleep { return CubbyLook(mood: .sleep, items: [.uykusapkasi, .ay], skin: c.skin) }
        if c.goal { return CubbyLook(mood: c.mood, items: [.taraftar, .kupa], skin: c.skin) }
        if c.match {
            let hand: [CubbyItem] = [.top, .vuvuzela, .duduk, .parmak]
            return CubbyLook(mood: c.mood, items: [.taraftar, hand[c.hour % hand.count]], skin: c.skin)
        }
        if c.mood == .music, let persona = CubbyPersona.forGenre(c.genre) {
            let usesLaptop = c.app == .code || c.app == .ai
            let items = usesLaptop ? persona.items.filter { $0.slot != .hand } + [.laptop] : persona.items
            return CubbyLook(mood: .music, items: items, skin: persona.skin)
        }
        if c.mood == .music, c.app == .code || c.app == .ai {
            return CubbyLook(mood: .music, items: [.kulaklik, .laptop], skin: c.skin)
        }
        if c.app == .game, c.mood != .music {
            let hand: CubbyItem = c.hour % 2 == 0 ? .kumanda : .joystick
            return CubbyLook(mood: c.mood, items: [.oyunkulakligi, hand], skin: c.skin)
        }
        let cold = c.temp.map { $0 <= 6 } ?? false
        let hot = c.temp.map { $0 >= 28 } ?? false
        // WMO: 51–67 yağmur, 80–82 sağanak, 95+ fırtına.
        let rain = c.weatherCode.map { (51...67).contains($0) || (80...82).contains($0) || $0 >= 95 } ?? false
        let day = (8..<19).contains(c.hour)

        if let seed = c.seed, seed % 3 == 0, c.mood == .idle, c.app == .none, c.feast == nil,
           !cold, !rain, !(hot && day), !c.lowBattery, !c.camera, !c.mic, !c.downloading {
            let persona = CubbyPersona.forHour(seed)
            return CubbyLook(mood: .idle, items: persona.items, skin: persona.skin)
        }

        var head: CubbyItem?
        switch c.feast {
        // Yılbaşına kadar arada başka şapkalar da görünsün.
        case .newYear where (c.seed ?? 0) % 2 == 0: head = .noel
        case .newYearEve: head = .parti
        case .halloween: head = .cadi
        default:
            if c.agentWorking, c.app == .code || c.app == .ai { head = .baret }
            else if c.app == .ai { head = .anten }
            else if cold { head = .bere }
        }
        if head == nil, c.mood == .idle { head = surprise(.head, c.seed) }
        if c.mood == .happy { head = c.feast == .newYear ? .noel : .parti }
        if c.mood == .music { head = .kulaklik }

        var hand: CubbyItem?
        if c.mood == .happy { hand = nil }
        else if c.lowBattery { hand = .fis }
        else if c.camera { hand = .papyon }
        else if c.mic { hand = .mikrofon }
        else if c.downloading { hand = .roket }
        else if let h = held(c) { hand = h }
        else if rain { hand = .semsiye }
        else if hot, day { hand = c.hour % 2 == 0 ? .karpuz : .dondurma }
        else if (6..<11).contains(c.hour) { hand = c.hour % 2 == 0 ? .kahve : .cay }
        else if c.mood == .music { hand = [.gitar, .davul, .saksafon, .kaset][(c.seed ?? c.hour) % 4] }
        else { hand = surprise(.hand, c.seed) }

        var items = [head, hand].compactMap { $0 }
        // Gözlük yalnız boşta: odakta kendi gözlüğü var, müzikte gözleri kapalı.
        if hot, day, c.app == .none, c.mood == .idle { items.append(.gozluk) }
        else if c.app == .video, c.mood == .idle { items.append(.ucboyut) }
        else if c.mood == .idle, let seed = c.seed, seed % 4 == 1, let f = surprise(.face, seed) { items.append(f) }
        return CubbyLook(mood: c.mood, items: items, skin: c.skin)
    }

    /// Bir işi ya da günü anlatan eşyalar rastgele çıkmaz, anlamı karışmasın.
    private static let meaningful: Set<CubbyItem> = [
        .noel, .parti, .uykusapkasi, .kulaklik, .bere, .baret, .cadi, .anten, .laptop, .buyutec, .firca, .kumanda, .misir, .kalem, .zarf, .kitap,
        .semsiye, .top, .kalp, .balkabagi, .bayrak, .seker, .fis, .papyon, .ay, .hediye, .mikrofon, .roket, .fener, .pasta, .gozluk, .ucboyut,
        .taraftar, .vuvuzela, .duduk, .kupa, .parmak, .oyunkulakligi, .joystick,
    ]

    private static func surprise(_ slot: CubbySlot, _ seed: Int?) -> CubbyItem? {
        guard let seed else { return nil }
        let pool = CubbyItem.all(in: slot).filter { !meaningful.contains($0) }
        return pool.isEmpty ? nil : pool[(seed &* 31 &+ seed / 24) % pool.count]
    }

    private static func held(_ c: Context) -> CubbyItem? {
        // Tek günlük kutlamalar yapılan işin önüne geçer.
        switch c.feast {
        case .valentine: return .kalp
        case .national: return .bayrak
        case .bayram: return .seker
        default: break
        }
        switch c.app {
        case .code, .ai: return .laptop
        case .research: return .buyutec
        case .design: return .firca
        case .game: return nil
        case .video: return .misir
        case .write: return .kalem
        case .read: return .kitap
        case .mail: return .zarf
        case .none:
            switch c.feast {
            case .newYear where (c.seed ?? 0) % 2 == 0: return .hediye
            case .newYearEve: return .konfeti
            case .halloween: return .balkabagi
            case .ramadan: return .fener
            default: return nil
            }
        }
    }
}
