import Foundation

/// Gardırop kategorileri. Her kıyafetin tam resmi `Kaynak/maskot/tam` içinde bulunur.
enum CubbyCategory: Hashable { case head, face, neck, hand }

enum CubbySkin: String, CaseIterable {
    case mor, mavi, turkuaz, yesil, sari, turuncu, kirmizi, pembe, beyaz, siyah
    case galaksi, lav, altin, krom, karpuz, cilek, ari, buz, gokkusagi

    private var names: (tr: String, en: String) {
        switch self {
        case .mor: ("Mor", "Purple")
        case .mavi: ("Mavi", "Blue")
        case .turkuaz: ("Turkuaz", "Turquoise")
        case .yesil: ("Yeşil", "Green")
        case .sari: ("Sarı", "Yellow")
        case .turuncu: ("Turuncu", "Orange")
        case .kirmizi: ("Kırmızı", "Red")
        case .pembe: ("Pembe", "Pink")
        case .beyaz: ("Beyaz", "White")
        case .siyah: ("Siyah", "Black")
        case .galaksi: ("Galaksi", "Galaxy")
        case .lav: ("Lav", "Lava")
        case .altin: ("Altın", "Gold")
        case .krom: ("Krom", "Chrome")
        case .karpuz: ("Karpuz", "Watermelon")
        case .cilek: ("Çilek", "Strawberry")
        case .ari: ("Arı", "Bee")
        case .buz: ("Buz", "Ice")
        case .gokkusagi: ("Gökkuşağı", "Rainbow")
        }
    }

    var title: String { Lang.isEnglish ? names.en : names.tr }

    var imageResource: (name: String, subdir: String) {
        self == .mor ? ("govde", "maskot") : (rawValue, "maskot/govde")
    }
}

extension CubbyOutfit {
    static let catalog: [(category: CubbyCategory, outfit: CubbyOutfit, tr: String, en: String)] = [
        (.head, .noel, "Noel şapkası", "Santa hat"),
        (.head, .parti, "Parti şapkası", "Party hat"),
        (.head, .uykusapkasi, "Uyku şapkası", "Nightcap"),
        (.head, .kulaklik, "Kulaklık", "Headphones"),
        (.head, .oyunkulakligi, "Oyuncu kulaklığı", "Gaming headset"),
        (.head, .bere, "Bere", "Beanie"),
        (.head, .taraftar, "Taraftar beresi", "Fan beanie"),
        (.head, .baret, "Baret", "Hard hat"),
        (.head, .tac, "Taç", "Crown"),
        (.head, .cadi, "Cadı şapkası", "Witch hat"),
        (.head, .pervane, "Pervaneli şapka", "Propeller cap"),
        (.head, .anten, "Anten", "Antennas"),
        (.head, .fes, "Fes", "Fez"),
        (.head, .samuray, "Samuray miğferi", "Samurai helmet"),
        (.head, .astronot, "Uzay kaskı", "Space helmet"),
        (.head, .kep, "Mezuniyet kepi", "Graduation cap"),
        (.head, .asci, "Aşçı şapkası", "Chef hat"),
        (.head, .korsan, "Korsan şapkası", "Pirate hat"),
        (.head, .kovboy, "Kovboy şapkası", "Cowboy hat"),
        (.head, .viking, "Viking miğferi", "Viking helmet"),
        (.head, .cicektac, "Çiçek taç", "Flower crown"),
        (.head, .sovalye, "Şövalye miğferi", "Knight helmet"),
        (.head, .dedektif, "Dedektif şapkası", "Detective hat"),
        (.head, .sihirbaz, "Büyücü şapkası", "Wizard hat"),
        (.head, .itfaiye, "İtfaiyeci kaskı", "Firefighter helmet"),
        (.head, .kaptan, "Kaptan şapkası", "Captain's cap"),
        (.head, .hasir, "Hasır şapka", "Straw hat"),
        (.head, .sombrero, "Sombrero", "Sombrero"),
        (.head, .silindir, "Silindir şapka", "Top hat"),
        (.head, .tavsan, "Tavşan kulağı", "Bunny ears"),
        (.head, .pompa, "Lavabo pompası", "Plunger"),
        (.head, .tost, "Tereyağlı tost", "Buttered toast"),
        (.head, .karpuzkask, "Karpuz kask", "Watermelon helmet"),
        (.head, .yumurta, "Sahanda yumurta", "Fried egg"),
        (.head, .koni, "Trafik konisi", "Traffic cone"),
        (.head, .tencere, "Tencere", "Cooking pot"),
        (.head, .muz, "Muz kabuğu", "Banana peel"),
        (.head, .gazete, "Gazete şapka", "Newspaper hat"),
        (.head, .yuva, "Kuş yuvası", "Bird nest"),
        (.head, .kedi, "Kedi kulağı", "Cat ears"),
        (.head, .kurbaga, "Kurbağa bere", "Frog beanie"),
        (.head, .ahtapot, "Ahtapot", "Octopus"),
        (.head, .unicorn, "Tek boynuz", "Unicorn horn"),
        (.head, .seytan, "Şeytan boynuzu", "Devil horns"),
        (.head, .hale, "Melek halesi", "Angel halo"),
        (.head, .bone, "Duş bonesi", "Shower cap"),
        (.head, .ampul, "Ampul", "Light bulb"),
        (.head, .hamburger, "Hamburger", "Hamburger"),
        (.head, .hippisac, "Hippi saçı", "Hippie hair"),
        (.head, .popsac, "Sarı peruk", "Blond wig"),
        (.head, .rocksac, "Rockçı saçı", "Rocker hair"),
        (.head, .yazma, "Yazma", "Headscarf"),
        (.head, .afro, "Afro", "Afro"),
        (.head, .ninja, "Ninja başlığı", "Ninja hood"),
        (.head, .mumya, "Mumya sargısı", "Mummy wraps"),
        (.head, .pilot, "Pilot başlığı", "Pilot cap"),
        (.head, .sporcusac, "Seksenler saçı", "Eighties hair"),
        (.head, .vampirsac, "Vampir saçı", "Vampire hair"),
        (.head, .mohawk, "Punk saçı", "Punk mohawk"),
        (.head, .rapcisapka, "Rapçi şapkası", "Rapper cap"),
        (.head, .muhendis, "Mühendis bareti", "Engineer helmet"),
        (.head, .kasket, "Kasket", "Flat cap"),
        (.head, .cerrah, "Cerrah bonesi", "Surgeon cap"),
        (.head, .polis, "Polis şapkası", "Police cap"),
        (.head, .uzayli, "Uzaylı başlığı", "Alien cap"),
        (.head, .kavuk, "Kavuk", "Sultan's turban"),
        (.face, .gozluk, "Güneş gözlüğü", "Sunglasses"),
        (.face, .monokl, "Monokl ve bıyık", "Monocle and moustache"),
        (.face, .ucboyut, "3B gözlük", "3D glasses"),
        (.face, .vr, "VR gözlüğü", "VR headset"),
        (.face, .piksel, "Piksel gözlük", "Pixel shades"),
        (.face, .maske, "Karnaval maskesi", "Carnival mask"),
        (.face, .snorkel, "Şnorkel", "Snorkel"),
        (.face, .burun, "Palyaço burnu", "Clown nose"),
        (.face, .gozbandi, "Göz bandı", "Eye patch"),
        (.face, .sakal, "Ak sakal", "White beard"),
        (.face, .kalpgozluk, "Kalpli gözlük", "Heart glasses"),
        (.neck, .papyon, "Papyon", "Bow tie"),
        (.neck, .zincir, "Altın zincir", "Gold chain"),
        (.neck, .bariskolye, "Barış kolyesi", "Peace necklace"),
        (.neck, .stetoskop, "Stetoskop", "Stethoscope"),
        (.neck, .kravat, "Kravat", "Necktie"),
        (.neck, .civili, "Çivili tasma", "Spiked collar"),
        (.neck, .tuylu, "Tüylü atkı", "Feather boa"),
        (.neck, .yelek, "İş yeleği", "Safety vest"),
        (.neck, .madalya, "Madalya", "Medal"),
        (.neck, .pelerin, "Pelerin", "Cape"),
        (.face, .hippigozluk, "Hippi gözlüğü", "Hippie glasses"),
        (.face, .altingozluk, "Altın gözlük", "Gold glasses"),
        (.face, .yildizgozluk, "Yıldız gözlük", "Star glasses"),
        (.face, .palabiyik, "Pala bıyık", "Big moustache"),
        (.face, .ninegozluk, "Nine gözlüğü", "Granny glasses"),
        (.hand, .laptop, "Laptop", "Laptop"),
        (.hand, .buyutec, "Büyüteç", "Magnifier"),
        (.hand, .kahve, "Kahve", "Coffee"),
        (.hand, .kitap, "Kitap", "Book"),
        (.hand, .firca, "Fırça", "Paintbrush"),
        (.hand, .kumanda, "Oyun kumandası", "Game controller"),
        (.hand, .joystick, "Joystick", "Joystick"),
        (.hand, .misir, "Patlamış mısır", "Popcorn"),
        (.hand, .kalem, "Kalem", "Pencil"),
        (.hand, .zarf, "Zarf", "Envelope"),
        (.hand, .semsiye, "Şemsiye", "Umbrella"),
        (.hand, .top, "Futbol topu", "Football"),
        (.hand, .vuvuzela, "Vuvuzela", "Stadium horn"),
        (.hand, .duduk, "Düdük", "Whistle"),
        (.hand, .kupa, "Kupa", "Trophy"),
        (.hand, .parmak, "Sünger parmak", "Foam finger"),
        (.hand, .megafon, "Megafon", "Megaphone"),
        (.hand, .kalp, "Kalp", "Heart"),
        (.hand, .balkabagi, "Balkabağı", "Pumpkin"),
        (.hand, .bayrak, "Bayrak", "Flag"),
        (.hand, .seker, "Şeker", "Candy"),
        (.hand, .fis, "Fiş", "Plug"),
        (.hand, .ay, "Ay", "Moon"),
        (.hand, .hediye, "Hediye", "Gift"),
        (.hand, .mikrofon, "Mikrofon", "Microphone"),
        (.hand, .dondurma, "Dondurma", "Ice cream"),
        (.hand, .karpuz, "Karpuz", "Watermelon"),
        (.hand, .roket, "Roket", "Rocket"),
        (.hand, .cay, "İnce belli çay", "Turkish tea"),
        (.hand, .simit, "Simit", "Simit"),
        (.hand, .durum, "Dürüm", "Wrap"),
        (.hand, .pizza, "Pizza", "Pizza"),
        (.hand, .donut, "Donut", "Donut"),
        (.hand, .kaset, "Kaset", "Cassette"),
        (.hand, .gitar, "Elektro gitar", "Electric guitar"),
        (.hand, .davul, "Davul", "Drum"),
        (.hand, .saksafon, "Saksafon", "Saxophone"),
        (.hand, .olta, "Olta", "Fishing rod"),
        (.hand, .ucurtma, "Uçurtma", "Kite"),
        (.hand, .kaykay, "Kaykay", "Skateboard"),
        (.hand, .basketbol, "Basketbol topu", "Basketball"),
        (.hand, .raket, "Tenis raketi", "Tennis racket"),
        (.hand, .dambil, "Dambıl", "Dumbbell"),
        (.hand, .boks, "Boks eldiveni", "Boxing glove"),
        (.hand, .satranc, "Satranç atı", "Chess knight"),
        (.hand, .zar, "Zar", "Dice"),
        (.hand, .fener, "Fener", "Lantern"),
        (.hand, .pasta, "Doğum günü pastası", "Birthday cake"),
        (.hand, .balon, "Balon", "Balloon"),
        (.hand, .konfeti, "Konfeti", "Party popper"),
        (.hand, .lale, "Lale buketi", "Tulips"),
        (.hand, .yonca, "Dört yapraklı yonca", "Four-leaf clover"),
        (.hand, .nazar, "Nazar boncuğu", "Evil-eye bead"),
        (.hand, .kumsaati, "Kum saati", "Hourglass"),
        (.hand, .calarsaat, "Çalar saat", "Alarm clock"),
        (.hand, .telefon, "Ahizeli telefon", "Retro phone"),
        (.hand, .kaktus, "Kaktüs", "Cactus"),
        (.hand, .tavuk, "Plastik tavuk", "Rubber chicken"),
        (.hand, .lav, "Lav lambası", "Lava lamp"),
        (.hand, .tuvaletkagidi, "Tuvalet kâğıdı", "Toilet paper"),
        (.hand, .asa, "Sihirli değnek", "Magic wand"),
        (.hand, .kilic, "Sünger kılıç", "Foam sword"),
        (.hand, .robot, "Teneke robot", "Tin robot"),
        (.hand, .mikroskop, "Mikroskop", "Microscope"),
        (.hand, .teyp, "Teyp", "Boombox"),
        (.hand, .proje, "Proje", "Blueprint"),
        (.hand, .tespih, "Tespih", "Prayer beads"),
        (.hand, .anahtar, "İngiliz anahtarı", "Wrench"),
    ]

    static func all(in category: CubbyCategory) -> [CubbyOutfit] {
        catalog.filter { $0.category == category }.map(\.outfit)
    }

    private static let byOutfit = Dictionary(uniqueKeysWithValues: catalog.map { ($0.outfit, $0) })

    var title: String { Self.byOutfit[self].map { Lang.isEnglish ? $0.en : $0.tr } ?? rawValue }

    /// Opak siperlikler ve göz bölgesini örten aksesuarlar yüzle birlikte çizildi.
    var staticEyes: Bool {
        switch self {
        case .sovalye, .gozluk, .monokl, .ucboyut, .vr, .piksel, .maske, .snorkel, .gozbandi,
             .kalpgozluk, .hippigozluk, .altingozluk, .yildizgozluk, .ninegozluk:
            true
        default:
            false
        }
    }
}
