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
    let outfit: CubbyOutfit
    let genres: [MusicFamily]

    var title: String { Lang.isEnglish ? en : tr }

    private init(_ id: String, _ tr: String, _ en: String, _ outfit: CubbyOutfit, genres: [MusicFamily] = []) {
        self.id = id
        self.tr = tr
        self.en = en
        self.outfit = outfit
        self.genres = genres
    }

    static let all: [Self] = [
        .init("rapci", "Rapçi", "Rapper", .rapcisapka, genres: [.rap]),
        .init("popcu", "Popçu", "Pop singer", .popsac, genres: [.pop]),
        .init("rockci", "Rockçı", "Rocker", .rocksac, genres: [.rock]),
        .init("punkci", "Punkçı", "Punk rocker", .mohawk, genres: [.punk]),
        .init("hippi", "Hippi", "Hippie", .hippisac, genres: [.reggae]),
        .init("seksenler", "Seksenler", "Eighties", .sporcusac),
        .init("cazci", "Cazcı", "Jazz musician", .saksafon, genres: [.jazz]),
        .init("dj", "DJ", "DJ", .kulaklik, genres: [.electronic]),
        .init("turkucu", "Türkücü", "Folk singer", .kasket, genres: [.folk]),
        .init("insaatci", "İnşaatçı", "Builder", .baret),
        .init("muhendis", "Mühendis", "Engineer", .muhendis),
        .init("doktor", "Doktor", "Doctor", .cerrah),
        .init("polis", "Polis", "Police officer", .polis),
        .init("asci", "Aşçı", "Chef", .asci),
        .init("pilot", "Pilot", "Pilot", .pilot),
        .init("itfaiyeci", "İtfaiyeci", "Firefighter", .itfaiye),
        .init("bilim-insani", "Bilim insanı", "Scientist", .mikroskop),
        .init("dayi", "Dayı", "Uncle", .kasket),
        .init("babaanne", "Babaanne", "Grandma", .yazma),
        .init("padisah", "Padişah", "Sultan", .kavuk),
        .init("durumcu", "Dürümcü", "Wrap maker", .fes),
        .init("ninja", "Ninja", "Ninja", .ninja),
        .init("samuray", "Samuray", "Samurai", .samuray),
        .init("korsan", "Korsan", "Pirate", .korsan),
        .init("vampir", "Vampir", "Vampire", .vampirsac),
        .init("mumya", "Mumya", "Mummy", .mumya),
        .init("uzayli", "Uzaylı", "Alien", .uzayli),
        .init("buyucu", "Büyücü", "Wizard", .sihirbaz),
        .init("dedektif", "Dedektif", "Detective", .dedektif),
        .init("kovboy", "Kovboy", "Cowboy", .kovboy),
        .init("viking", "Viking", "Viking", .viking),
        .init("astronot", "Astronot", "Astronaut", .astronot),
        .init("prens", "Prens", "Prince", .tac),
        .init("prenses", "Prenses", "Princess", .tac),
        .init("boksor", "Boksör", "Boxer", .boks),
        .init("sporcu", "Sporcu", "Athlete", .basketbol),
        .init("balikci", "Balıkçı", "Angler", .olta),
        .init("tatilci", "Tatilci", "Vacationer", .hasir),
        .init("kahvalti", "Kahvaltı", "Breakfast", .yumurta),
        .init("deli-profesor", "Deli profesör", "Mad professor", .ampul),
        .init("tavuk-kral", "Tavuk kral", "Chicken king", .tavuk),
        .init("maestro", "Maestro", "Maestro", .asa, genres: [.classical]),
        .init("soul", "Soul şarkıcısı", "Soul singer", .afro, genres: [.rnb]),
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
