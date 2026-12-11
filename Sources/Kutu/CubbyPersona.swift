import Foundation

enum MusicFamily: String, CaseIterable {
    case rap, pop, rock, punk, electronic, jazz, folk, reggae, classical, rnb

    static func classify(_ genre: String) -> Self? {
        let normalized = genre.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let words = normalized.split { !$0.isLetter && !$0.isNumber }
        func has(_ aliases: String...) -> Bool { aliases.contains { words.contains(Substring($0)) } }

        let hipHop = zip(words, words.dropFirst()).contains { $0 == "hip" && $1 == "hop" }
        if has("rap", "trap", "hiphop") || hipHop { return .rap }
        if has("metal", "punk", "hardcore") { return .punk }
        if has("rock", "alternative") { return .rock }
        if has("rnb", "soul") || normalized.contains("r&b") || normalized.contains("rhythm and blues") { return .rnb }
        if has("electronic", "electronica", "dance", "house", "techno") { return .electronic }
        if has("jazz", "blues") { return .jazz }
        if has("folk", "halk", "arabesque", "arabesk", "turku", "fantezi") { return .folk }
        if has("reggae") { return .reggae }
        if has("classical", "klasik") { return .classical }
        if has("pop") { return .pop }
        return nil
    }
}

struct CubbyPersona: Identifiable {
    let id: String
    let tr: String
    let en: String
    let skin: CubbySkin
    let items: [CubbyItem]
    let genres: [MusicFamily]

    var title: String { Lang.isEnglish ? en : tr }

    private init(_ id: String, _ tr: String, _ en: String, _ skin: CubbySkin,
                 _ items: [CubbyItem], genres: [MusicFamily] = []) {
        self.id = id
        self.tr = tr
        self.en = en
        self.skin = skin
        self.items = items
        self.genres = genres
    }

    static let all: [Self] = [
        .init("rapci", "Rapçi", "Rapper", .mavi, [.rapcisapka, .altingozluk, .zincir, .teyp], genres: [.rap]),
        .init("popcu", "Popçu", "Pop singer", .pembe, [.popsac, .yildizgozluk, .tuylu, .mikrofon], genres: [.pop]),
        .init("rockci", "Rockçı", "Rocker", .kirmizi, [.rocksac, .gozluk, .civili, .gitar], genres: [.rock]),
        .init("punkci", "Punkçı", "Punk rocker", .turkuaz, [.mohawk, .piksel, .civili, .gitar], genres: [.punk]),
        .init("hippi", "Hippi", "Hippie", .yesil, [.hippisac, .hippigozluk, .bariskolye, .lale], genres: [.reggae]),
        .init("seksenler", "Seksenler", "Eighties", .turuncu, [.sporcusac, .ucboyut, .madalya, .kaset]),
        .init("cazci", "Cazcı", "Jazz musician", .mavi, [.silindir, .papyon, .saksafon], genres: [.jazz]),
        .init("dj", "DJ", "DJ", .turkuaz, [.kulaklik, .vr, .teyp], genres: [.electronic]),
        .init("turkucu", "Türkücü", "Folk singer", .turuncu, [.kasket, .palabiyik, .tespih], genres: [.folk]),
        .init("insaatci", "İnşaatçı", "Builder", .mavi, [.baret, .yelek, .anahtar]),
        .init("muhendis", "Mühendis", "Engineer", .buz, [.muhendis, .yelek, .proje]),
        .init("doktor", "Doktor", "Doctor", .beyaz, [.cerrah, .stetoskop, .kalem]),
        .init("polis", "Polis", "Police officer", .mavi, [.polis, .gozluk, .kravat, .megafon]),
        .init("asci", "Aşçı", "Chef", .kirmizi, [.asci, .palabiyik, .pizza]),
        .init("pilot", "Pilot", "Pilot", .krom, [.pilot, .gozluk, .roket]),
        .init("itfaiyeci", "İtfaiyeci", "Firefighter", .turuncu, [.itfaiye, .yelek, .fener]),
        .init("bilim-insani", "Bilim insanı", "Scientist", .buz, [.kep, .ninegozluk, .mikroskop]),
        .init("dayi", "Dayı", "Uncle", .sari, [.kasket, .palabiyik, .cay]),
        .init("babaanne", "Babaanne", "Grandma", .cilek, [.yazma, .ninegozluk, .cay]),
        .init("padisah", "Padişah", "Sultan", .altin, [.kavuk, .sakal, .pelerin, .tespih]),
        .init("durumcu", "Dürümcü", "Wrap maker", .turuncu, [.fes, .palabiyik, .durum]),
        .init("ninja", "Ninja", "Ninja", .mor, [.ninja, .kilic]),
        .init("samuray", "Samuray", "Samurai", .kirmizi, [.samuray, .kilic]),
        .init("korsan", "Korsan", "Pirate", .turuncu, [.korsan, .gozbandi, .kilic]),
        .init("vampir", "Vampir", "Vampire", .beyaz, [.vampirsac, .pelerin]),
        .init("mumya", "Mumya", "Mummy", .sari, [.mumya, .fener]),
        .init("uzayli", "Uzaylı", "Alien", .yesil, [.uzayli, .robot]),
        .init("buyucu", "Büyücü", "Wizard", .mor, [.sihirbaz, .sakal, .pelerin, .asa]),
        .init("dedektif", "Dedektif", "Detective", .krom, [.dedektif, .monokl, .kravat, .buyutec]),
        .init("kovboy", "Kovboy", "Cowboy", .turuncu, [.kovboy, .palabiyik, .kaktus]),
        .init("viking", "Viking", "Viking", .buz, [.viking, .sakal, .kilic]),
        .init("astronot", "Astronot", "Astronaut", .galaksi, [.astronot, .roket]),
        .init("prens", "Prens", "Prince", .mavi, [.tac, .pelerin, .kilic]),
        .init("prenses", "Prenses", "Princess", .pembe, [.tac, .pelerin, .lale]),
        .init("boksor", "Boksör", "Boxer", .kirmizi, [.madalya, .boks]),
        .init("sporcu", "Sporcu", "Athlete", .turkuaz, [.sporcusac, .madalya, .basketbol]),
        .init("balikci", "Balıkçı", "Angler", .yesil, [.kaptan, .olta]),
        .init("tatilci", "Tatilci", "Vacationer", .karpuz, [.hasir, .gozluk, .dondurma]),
        .init("kahvalti", "Kahvaltı", "Breakfast", .sari, [.yumurta, .simit]),
        .init("deli-profesor", "Deli profesör", "Mad professor", .gokkusagi, [.ampul, .ucboyut, .mikroskop]),
        .init("tavuk-kral", "Tavuk kral", "Chicken king", .altin, [.tac, .pelerin, .tavuk]),
        .init("maestro", "Maestro", "Maestro", .krom, [.silindir, .papyon, .asa], genres: [.classical]),
        .init("soul", "Soul şarkıcısı", "Soul singer", .lav, [.afro, .altingozluk, .papyon, .mikrofon], genres: [.rnb]),
    ]

    static func forGenre(_ genre: String?) -> Self? {
        guard let genre, let family = MusicFamily.classify(genre) else { return nil }
        return all.first { $0.genres.contains(family) }
    }

    static func forHour(_ seed: Int) -> Self {
        var hash = UInt64(truncatingIfNeeded: seed / 3)
        hash = (hash ^ (hash >> 30)) &* 0xBF58476D1CE4E5B9
        hash = (hash ^ (hash >> 27)) &* 0x94D049BB133111EB
        hash ^= hash >> 31
        return all[Int(hash % UInt64(all.count))]
    }
}
