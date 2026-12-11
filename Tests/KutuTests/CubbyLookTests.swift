import Testing
import XCTest
@testable import Kutu

@Test(arguments: NotchController.Activity.allCases)
func cubbyPosition(activity: NotchController.Activity) {
    let legacyActivities: [NotchController.Activity] = [.none, .music, .focus, .download, .agentDone, .agentWorking]
    #expect(NotchController.catInRight(activity: activity, fixed: true, catOn: true))
    #expect(NotchController.catInRight(activity: activity, fixed: false, catOn: true) == legacyActivities.contains(activity))
    #expect(!NotchController.catInRight(activity: activity, fixed: true, catOn: false))
    #expect(!NotchController.catInRight(activity: activity, fixed: false, catOn: false))
}

final class CubbyLookTests: XCTestCase {
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private func feast(_ y: Int, _ m: Int, _ d: Int, turkey: Bool = true) -> Feast? {
        Feast.on(date(y, m, d), turkey: turkey, timeZone: TimeZone(identifier: "Europe/Istanbul")!)
    }

    func testFeasts() {
        XCTAssertEqual(feast(2026, 12, 20), .newYear)
        XCTAssertEqual(feast(2026, 12, 31), .newYearEve)
        XCTAssertEqual(feast(2027, 1, 1), .newYearEve)
        XCTAssertNil(feast(2027, 1, 4))
        XCTAssertEqual(feast(2026, 10, 29), .national)
        XCTAssertEqual(feast(2026, 10, 29, turkey: false), .halloween)
        XCTAssertEqual(feast(2026, 3, 20), .bayram) // Ramazan Bayramı 2026
        XCTAssertNil(feast(2026, 3, 20, turkey: false))
        XCTAssertEqual(feast(2026, 2, 19), .ramadan)
        XCTAssertNil(feast(2026, 2, 18))
        XCTAssertEqual(feast(2027, 3, 8), .ramadan)
        XCTAssertEqual(feast(2027, 3, 11), .bayram)
        XCTAssertNil(feast(2027, 3, 12))
        XCTAssertEqual(feast(2027, 5, 19), .national) // Kurban Bayramı'nın 4. günü de olsa 19 Mayıs
    }

    func testAppKinds() {
        XCTAssertEqual(AppKind.of(id: "com.apple.dt.Xcode", category: nil), .code)
        XCTAssertEqual(AppKind.of(id: "com.google.Chrome", category: "public.app-category.productivity"), .research)
        XCTAssertEqual(AppKind.of(id: "com.ornek.oyun", category: "public.app-category.puzzle-games"), .game)
        XCTAssertEqual(AppKind.of(id: "com.apple.finder", category: nil), .none)
    }

    func testPriorities() {
        var c = CubbyLook.Context(app: .code, feast: .newYear)
        XCTAssertEqual(CubbyLook.choose(c).items, [.noel, .laptop])
        c.mood = .music
        XCTAssertEqual(CubbyLook.choose(c).items, [.kulaklik, .laptop])
        c.mood = .sleep
        XCTAssertEqual(CubbyLook.choose(c).items, [.uykusapkasi, .ay])
        c.dressUp = false
        XCTAssertEqual(CubbyLook.choose(c), CubbyLook(mood: .idle)) // hep aynı, seçim yok: sade
        c.fixed = [.yumurta, .tavuk]
        XCTAssertEqual(CubbyLook.choose(c), CubbyLook(mood: .idle, items: [.yumurta, .tavuk]))
        XCTAssertEqual(CubbyLook.choose(.init(app: .code, feast: .national)).items, [.bayrak])
        XCTAssertEqual(CubbyLook.choose(.init(weatherCode: 63)).items, [.semsiye])
        XCTAssertEqual(CubbyLook.choose(.init()).items, [])
    }

    /// Boşta her saat bir şey çıkar, aynı yuvaya iki eşya gelmez, terminalde hep laptop.
    func testSurprises() {
        var seen = Set<CubbyItem>()
        for seed in 0..<600 {
            let items = CubbyLook.choose(.init(seed: seed)).items
            XCTAssertEqual(Set(items.map(\.slot)).count, items.count, "\(items)")
            seen.formUnion(items)
            XCTAssertTrue(CubbyLook.choose(.init(seed: seed, app: .code)).items.contains(.laptop))
        }
        XCTAssertGreaterThan(seen.count, 60)
        XCTAssertTrue(seen.contains(.pervane))
        XCTAssertTrue(seen.isDisjoint(with: [.taraftar, .vuvuzela, .duduk, .kupa, .parmak, .oyunkulakligi, .joystick]))
    }

    func testCatalogIsComplete() {
        XCTAssertEqual(Set(CubbyItem.catalog.map(\.item)), Set(CubbyItem.allCases))
        XCTAssertEqual(CubbyItem.catalog.count, CubbyItem.allCases.count)
    }

    func testDecorFollowsSeason() {
        XCTAssertEqual(PanelDecor.auto(date(2026, 12, 12), feast: feast(2026, 12, 12)), .yilbasi)
        XCTAssertEqual(PanelDecor.auto(date(2027, 1, 20), feast: feast(2027, 1, 20)), .kar)
        XCTAssertEqual(PanelDecor.auto(date(2027, 4, 2), feast: feast(2027, 4, 2)), .bahar)
        XCTAssertEqual(PanelDecor.auto(date(2027, 10, 29), feast: feast(2027, 10, 29)), .bayrak)
        XCTAssertNil(PanelDecor.current("kapali"))
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Kaynak/maskot/kose")
        for d in PanelDecor.allCases { XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(d.rawValue).png").path), d.rawValue) }
    }

    /// Her eşyanın resmi pakete giriyor mu?
    func testEveryItemHasAnImage() {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Kaynak/maskot/esya")
        for i in CubbyItem.allCases {
            XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(i.rawValue).png").path), i.rawValue)
        }
    }
}

@Test(arguments: [MascotMood.idle, .music, .focus, .happy])
func matchOutfit(mood: MascotMood) {
    let hands: [CubbyItem] = [.top, .vuvuzela, .duduk, .parmak]
    var context = CubbyLook.Context(mood: mood, skin: .mavi, app: .ai, feast: .newYear,
                                    match: true, lowBattery: true, agentWorking: true, temp: 0)
    for hour in 0..<24 {
        context.hour = hour
        #expect(CubbyLook.choose(context) == CubbyLook(mood: mood, items: [.taraftar, hands[hour % hands.count]], skin: .mavi))
    }
    context.goal = true
    #expect(CubbyLook.choose(context).items == [.taraftar, .kupa])
    context.match = false
    #expect(CubbyLook.choose(context).items == [.taraftar, .kupa])
    context.match = true
    context.mood = .sleep
    #expect(CubbyLook.choose(context).items == [.uykusapkasi, .ay])
}

@Test func gamingOutfit() {
    #expect(CubbyLook.choose(.init(app: .game, agentWorking: true, hour: 12)).items == [.oyunkulakligi, .kumanda])
    #expect(CubbyLook.choose(.init(app: .game, feast: .newYear, hour: 13)).items == [.oyunkulakligi, .joystick])
    #expect(CubbyLook.choose(.init(app: .game, match: true)).items == [.taraftar, .top])
}

@Test func newItemPlacementAndMotion() {
    #expect(CubbyItem.kulaklik.place == (0.5, 0.60, 1.04, 0))
    #expect(CubbyItem.oyunkulakligi.place == CubbyItem.kulaklik.place)
    #expect(CubbyItem.kulaklik.behindEyes)
    #expect(CubbyItem.oyunkulakligi.behindEyes)
    #expect(CubbyItem.taraftar.place == CubbyItem.bere.place)
    #expect(CubbyItem.vr.slot == .face)
    for item in [CubbyItem.vuvuzela, .parmak, .megafon, .joystick] {
        #expect(item.motion == .wiggle)
    }
    #expect(CubbyItem.kupa.motion == .hop)
}

@Test(arguments: [AppKind.code, .ai, .research, .design, .game, .video, .write, .read, .mail, .none])
func hardHatRequiresAgentAndWorkApp(app: AppKind) {
    #expect(CubbyLook.choose(.init(app: app, agentWorking: true)).items.contains(.baret) == (app == .code || app == .ai))
    #expect(!CubbyLook.choose(.init(app: app)).items.contains(.baret))
}

@Test func savedSkinAndFixedOutfit() {
    var settings = Settings()
    #expect(settings.cubbySkin == .mor)
    settings.cubbyRenk = "bilinmeyen"
    #expect(settings.cubbySkin == .mor)
    settings.cubbyRenk = "galaksi"
    let chosen = CubbyLook.choose(.init(mood: .sleep, skin: settings.cubbySkin, dressUp: false,
                                       fixed: [.bere, .taraftar, .vr, .joystick, .kumanda]))
    #expect(chosen.mood == .idle)
    #expect(chosen.skin == .galaksi)
    #expect(chosen.items == [.bere, .vr, .joystick])
}

@Test(arguments: CubbySkin.allCases)
func everySkinHasItsOwnImage(skin: CubbySkin) {
    let resource = skin.imageResource
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../Kaynak").appendingPathComponent(resource.subdir)
        .appendingPathComponent("\(resource.name).png")
    #expect(FileManager.default.fileExists(atPath: url.path))
}

@Test func personaCatalog() {
    let personas = CubbyPersona.all
    #expect(personas.count >= 40)
    #expect(Set(personas.map(\.id)).count == personas.count)
    #expect(Set(personas.flatMap(\.genres)) == Set(MusicFamily.allCases))
    #expect(personas.flatMap(\.genres).count == MusicFamily.allCases.count)
    for persona in personas {
        #expect(!persona.tr.isEmpty && !persona.en.isEmpty)
        #expect(Set(persona.items.map(\.slot)).count == persona.items.count, "\(persona.id)")
    }

    let images = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../Kaynak/maskot/esya")
    let names = (try? FileManager.default.contentsOfDirectory(atPath: images.path)) ?? []
    #expect(Set(names.filter { $0.hasSuffix(".png") }) == Set(CubbyItem.allCases.map { "\($0.rawValue).png" }))
}

@Test func neckPlacement() {
    #expect(CubbyItem.papyon.slot == .neck)
    #expect(CubbyItem.ninegozluk.opacity == 0.55)
    #expect(CubbyItem.hippigozluk.opacity == 0.55)
    #expect(CubbyItem.mumya.behindEyes)
    for item in CubbyItem.all(in: .neck) {
        let placement = item.place
        let half = placement.width * CubbyItems.ratio(item) * CubbyLive.aspect / 2
        #expect(abs(placement.y + half - 0.34) < 0.0001)
        #expect(placement.y - half >= -0.0401)
        #expect(placement.x == 0.487)
    }
}

@Test(arguments: [
    ("Turkish Hip-Hop/Rap", "rapci"), ("Hip‑Hop", "rapci"), ("Trap", "rapci"),
    ("Turkish Pop", "popcu"), ("Alternative Folk", "rockci"), ("Rock", "rockci"),
    ("Heavy Metal", "punkci"), ("Punk", "punkci"), ("Dance", "dj"), ("House", "dj"),
    ("Techno", "dj"), ("Electronic", "dj"), ("Jazz", "cazci"), ("Blues", "cazci"),
    ("Turkish Folk", "turkucu"), ("Türkü", "turkucu"), ("Arabesque", "turkucu"),
    ("Fantezi", "turkucu"), ("Halk Müziği", "turkucu"), ("Reggae", "hippi"),
    ("Classical", "maestro"), ("R&B/Soul", "soul"), ("RNB", "soul"),
])
func genresSelectPersonas(genre: String, persona: String) {
    #expect(CubbyPersona.forGenre(genre)?.id == persona)
}

@Test func musicOutfitPriorityAndLaptop() {
    let persona = CubbyPersona.forGenre("Turkish Hip-Hop/Rap")!
    var context = CubbyLook.Context(mood: .music, skin: .buz, app: .game, feast: .national,
                                    goal: true, match: true, weatherCode: 63, genre: "Turkish Hip-Hop/Rap")
    context.mood = .sleep
    #expect(CubbyLook.choose(context).items == [.uykusapkasi, .ay])
    context.mood = .music
    #expect(CubbyLook.choose(context).items == [.taraftar, .kupa])
    context.goal = false
    #expect(CubbyLook.choose(context).items == [.taraftar, .top])
    context.match = false
    #expect(CubbyLook.choose(context) == CubbyLook(mood: .music, items: persona.items, skin: persona.skin))
    context.app = AppKind.of(id: "com.apple.Terminal", category: nil)
    #expect(CubbyLook.choose(context).items == persona.items.filter { $0.slot != .hand } + [.laptop])
    context.genre = "Bilinmeyen"
    #expect(CubbyLook.choose(context) == CubbyLook(mood: .music, items: [.kulaklik, .laptop], skin: .buz))
    context.dressUp = false
    context.fixed = [.papyon, .teyp]
    #expect(CubbyLook.choose(context) == CubbyLook(mood: .idle, items: [.papyon, .teyp], skin: .buz))
}

@Test func idlePersonaEveryThirdHour() {
    let seed = 12
    let persona = CubbyPersona.forHour(seed)
    var context = CubbyLook.Context(skin: .ari, seed: seed)
    #expect(CubbyLook.choose(context) == CubbyLook(mood: .idle, items: persona.items, skin: persona.skin))
    for offset in 1...2 {
        context.seed = seed + offset
        #expect(CubbyLook.choose(context).skin == .ari)
    }
    context.seed = seed
    context.weatherCode = 63
    #expect(CubbyLook.choose(context).skin == .ari)
    #expect(CubbyLook.choose(context).items.contains(.semsiye))
    context.weatherCode = nil
    context.feast = .newYear
    #expect(CubbyLook.choose(context).skin == .ari)
    context.feast = nil
    context.app = .code
    #expect(CubbyLook.choose(context).skin == .ari)
    #expect(CubbyLook.choose(context).items.contains(.laptop))
}

@Test func iTunesGenreMatchesArtist() throws {
    let data = Data("""
        {"results": [
          {"artistName": "Başka Sanatçı", "primaryGenreName": "Rock"},
          {"artistName": "Sezen Aksu & Konuk", "primaryGenreName": "Pop"},
          {"artistName": "Sezén Aksu", "primaryGenreName": "Turkish Pop"},
          {"artistName": "CÉZA", "primaryGenreName": "Turkish Hip-Hop/Rap"},
          {"artistName": "Işın Karaca", "primaryGenreName": "Turkish Pop"},
          {"primaryGenreName": "Classical"}
        ]}
        """.utf8)
    let reply = try JSONDecoder().decode(NowPlaying.SearchReply.self, from: data)
    #expect(reply.genre(for: "SEZEN AKSU") == "Turkish Pop")
    #expect(reply.genre(for: "Sezen Aksu & Konuklar") == "Pop")
    #expect(reply.genre(for: "ceza feat. konuk") == "Turkish Hip-Hop/Rap")
    #expect(reply.genre(for: "IŞIN KARACA") == "Turkish Pop")
    #expect(reply.genre(for: "Bilinmeyen") == nil)
    #expect(reply.genre(for: "") == nil)
}

@MainActor
@Test(arguments: [("--test-muzik", "Turkish Hip-Hop/Rap"), ("--test-muzik-rock", "Rock")])
func musicDemo(flag: String, genre: String) {
    let media = NowPlaying(arguments: [flag])
    #expect(media.playing)
    #expect(media.track?.duration == 200)
    #expect(media.track?.genre == genre)
    #expect(media.artwork != nil)
}
