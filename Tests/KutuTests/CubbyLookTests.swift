import ImageIO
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
        var context = CubbyLook.Context(app: .code, feast: .newYear)
        XCTAssertEqual(CubbyLook.choose(context).outfit, .noel)
        context.mood = .music
        XCTAssertEqual(CubbyLook.choose(context).outfit, .kulaklik)
        context.mood = .sleep
        XCTAssertEqual(CubbyLook.choose(context).outfit, .uykusapkasi)
        context.dressUp = false
        XCTAssertEqual(CubbyLook.choose(context), CubbyLook(mood: .idle))
        context.fixed = .yumurta
        XCTAssertEqual(CubbyLook.choose(context), CubbyLook(mood: .idle, outfit: .yumurta))
        XCTAssertEqual(CubbyLook.choose(.init(app: .code, feast: .national)).outfit, .bayrak)
        XCTAssertEqual(CubbyLook.choose(.init(weatherCode: 63)).outfit, .semsiye)
        XCTAssertNil(CubbyLook.choose(.init()).outfit)
    }

    func testSurprises() {
        var seen = Set<CubbyOutfit>()
        for seed in 0..<600 {
            if let outfit = CubbyLook.choose(.init(seed: seed)).outfit { seen.insert(outfit) }
            XCTAssertEqual(CubbyLook.choose(.init(seed: seed, app: .code)).outfit, .laptop)
        }
        XCTAssertGreaterThan(seen.count, 60)
        XCTAssertTrue(seen.contains(.pervane))
        XCTAssertTrue(seen.isDisjoint(with: [.taraftar, .vuvuzela, .duduk, .kupa, .parmak, .oyunkulakligi, .joystick]))
    }

    func testCatalogIsComplete() {
        XCTAssertEqual(Set(CubbyOutfit.catalog.map(\.outfit)), Set(CubbyOutfit.allCases))
        XCTAssertEqual(CubbyOutfit.catalog.count, CubbyOutfit.allCases.count)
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

    func testEveryOutfitHasAnAlignedCanvas() {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Kaynak/maskot/tam")
        var missing: [String] = []
        for outfit in CubbyOutfit.allCases {
            let url = dir.appendingPathComponent("\(outfit.rawValue).png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                missing.append(outfit.rawValue)
                continue
            }
            XCTAssertEqual(image.width, Int(CubbyArt.canvasSize.width), outfit.rawValue)
            XCTAssertEqual(image.height, Int(CubbyArt.canvasSize.height), outfit.rawValue)
        }
        XCTAssertTrue(missing.isEmpty, "Eksik çizimler: \(missing.sorted().joined(separator: ", "))")
    }
}

@Test(arguments: [MascotMood.idle, .music, .focus, .happy])
func matchOutfit(mood: MascotMood) {
    let outfits: [CubbyOutfit] = [.top, .vuvuzela, .duduk, .parmak]
    var context = CubbyLook.Context(mood: mood, app: .ai, feast: .newYear,
                                    match: true, lowBattery: true, agentWorking: true, temp: 0)
    for hour in 0..<24 {
        context.hour = hour
        #expect(CubbyLook.choose(context) == CubbyLook(mood: mood, outfit: outfits[hour % outfits.count]))
    }
    context.goal = true
    #expect(CubbyLook.choose(context).outfit == .kupa)
    context.match = false
    #expect(CubbyLook.choose(context).outfit == .kupa)
    context.match = true
    context.mood = .sleep
    #expect(CubbyLook.choose(context).outfit == .uykusapkasi)
}

@Test func gamingOutfit() {
    #expect(CubbyLook.choose(.init(app: .game, agentWorking: true, hour: 12)).outfit == .kumanda)
    #expect(CubbyLook.choose(.init(app: .game, feast: .newYear, hour: 13)).outfit == .joystick)
    #expect(CubbyLook.choose(.init(app: .game, match: true)).outfit == .top)
}

@Test func outfitsWithStaticEyes() {
    #expect(CubbyOutfit.gozluk.staticEyes)
    #expect(CubbyOutfit.vr.staticEyes)
    #expect(CubbyOutfit.monokl.staticEyes)
    #expect(CubbyOutfit.snorkel.staticEyes)
    #expect(!CubbyOutfit.burun.staticEyes)
    #expect(!CubbyOutfit.astronot.staticEyes)
    #expect(!CubbyOutfit.laptop.staticEyes)
}

@Test(arguments: [AppKind.code, .ai, .research, .design, .game, .video, .write, .read, .mail, .none])
func hardHatRequiresAgentAndWorkApp(app: AppKind) {
    #expect((CubbyLook.choose(.init(app: app, agentWorking: true)).outfit == .baret) == (app == .code || app == .ai))
    #expect(CubbyLook.choose(.init(app: app)).outfit != .baret)
}

@Test func savedSkinAndFixedOutfit() throws {
    let old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings())) as? [String: Any]
    var json = try #require(old)
    json["cubbySabit"] = ["bilinmeyen", "bere", "vr"]
    var settings = try JSONDecoder().decode(Settings.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(settings.cubbySkin == .mor)
    #expect(settings.cubbyOutfit == .bere)
    settings.cubbyRenk = "galaksi"
    let chosen = CubbyLook.choose(.init(mood: .sleep, skin: settings.cubbySkin, dressUp: false,
                                       fixed: settings.cubbyOutfit))
    #expect(chosen == CubbyLook(mood: .idle, skin: .galaksi))
    settings.cubbyOutfit = .tac
    #expect(settings.cubbyOutfit == .tac)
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
    var context = CubbyLook.Context(mood: .music, app: .game, feast: .newYear,
                                    goal: true, match: true, weatherCode: 63, genre: "Turkish Hip-Hop/Rap")
    context.mood = .sleep
    #expect(CubbyLook.choose(context).outfit == .uykusapkasi)
    context.mood = .music
    #expect(CubbyLook.choose(context).outfit == .kupa)
    context.goal = false
    #expect(CubbyLook.choose(context).outfit == .top)
    context.match = false
    #expect(CubbyLook.choose(context).outfit == persona.outfit)
    context.app = AppKind.of(id: "com.apple.Terminal", category: nil)
    #expect(CubbyLook.choose(context).outfit == persona.outfit)
    context.genre = "Bilinmeyen"
    #expect(CubbyLook.choose(context).outfit == .kulaklik)
    context.mood = .focus
    context.feast = nil
    #expect(CubbyLook.choose(context).outfit == .laptop)
    context.skin = .buz
    #expect(CubbyLook.choose(context) == CubbyLook(mood: .focus, skin: .buz))
}

@Test func idlePersonaEveryThirdHour() {
    let seed = 12
    let persona = CubbyPersona.forHour(seed)
    var context = CubbyLook.Context(seed: seed)
    #expect(CubbyLook.choose(context).outfit == persona.outfit)
    context.weatherCode = 63
    #expect(CubbyLook.choose(context).outfit == .semsiye)
    context.weatherCode = nil
    context.feast = .newYear
    #expect(CubbyLook.choose(context).outfit == .noel)
    context.feast = nil
    context.app = .code
    #expect(CubbyLook.choose(context).outfit == .laptop)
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
