import AppKit
import Darwin

nonisolated private func fetchJSON(_ url: URL) async -> Any? {
    guard MusicDemo.active == nil else { return nil }
    var r = URLRequest(url: url, timeoutInterval: 10)
    r.setValue("Cubby/1.0 (macOS notch app)", forHTTPHeaderField: "User-Agent")
    guard let (d, resp) = try? await URLSession.shared.data(for: r),
          (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
    return try? JSONSerialization.jsonObject(with: d)
}

// MARK: - Hava (open-meteo, anahtarsız)

@MainActor
final class Weather: ObservableObject {
    struct Day: Equatable { let date: Date; let code: Int; let hi: Double; let lo: Double }
    struct Hour: Equatable { let date: Date; let code: Int; let temp: Double; let isDay: Bool }
    struct Now: Equatable { let temp: Double; let code: Int; let isDay: Bool; let place: String; let days: [Day]; var hours: [Hour] = [] }

    @Published private(set) var now: Now?
    @Published private(set) var problem: String?

    enum Source: Equatable {
        case location(lat: Double, lon: Double)
        case city(String)
        case none
    }

    nonisolated static func source(useLocation: Bool, fix: Location.Fix?, city: String) -> Source {
        if useLocation, let fix { return .location(lat: fix.lat, lon: fix.lon) }
        let city = city.trimmingCharacters(in: .whitespacesAndNewlines)
        return city.isEmpty ? .none : .city(city)
    }

    private var source = Source.none
    private var language = ""
    private var locationName = ""
    private var requestedAt: Date?
    private var request: Task<Void, Never>?
    private var timer: Timer?

    init() {
        // Kapalı çentikte de derece görünüyor; panel hiç açılmasa da eskimesin.
        let t = Timer(timeInterval: 20 * 60 + 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func setCity(_ city: String) {
        configure(useLocation: false, fix: nil, city: city)
    }

    func configure(useLocation: Bool, fix: Location.Fix?, city: String) {
        let next = Self.source(useLocation: useLocation, fix: fix, city: city)
        let name = (fix?.language == Lang.code ? fix?.place : nil) ?? L("Konumum")
        if case .location = next, name != locationName, let current = now, source == next {
            now = Now(temp: current.temp, code: current.code, isDay: current.isDay,
                      place: name, days: current.days, hours: current.hours)
        }
        locationName = name
        let cityLanguageChanged: Bool
        if case .city = next { cityLanguageChanged = language != Lang.code }
        else { cityLanguageChanged = false }
        guard source != next || cityLanguageChanged else { return }
        request?.cancel()
        request = nil
        requestedAt = nil
        if source != next { now = nil }
        problem = nil
        source = next
        language = Lang.code
        refresh()
    }

    /// Tahmini panel açılışı ve uyanma gibi olaylarda yenile.
    func refresh() {
        guard source != .none, request == nil,
              requestedAt.map({ Date().timeIntervalSince($0) >= 20 * 60 }) ?? true else { return }
        requestedAt = Date()
        let source = self.source
        let language = self.language
        request = Task { [weak self] in
            guard let self else { return }
            defer { if !Task.isCancelled { self.request = nil } }
            switch source {
            case .none: return
            case let .location(lat, lon):
                await load(lat: lat, lon: lon, place: nil)
            case let .city(city):
                var g = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
                g.queryItems = [.init(name: "name", value: city), .init(name: "count", value: "1"),
                                .init(name: "language", value: language)]
                let geo = await fetchJSON(g.url!) as? [String: Any]
                guard !Task.isCancelled else { return }
                guard let first = (geo?["results"] as? [[String: Any]])?.first,
                      let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double else {
                    problem = L("Şehir bulunamadı")
                    return
                }
                await load(lat: lat, lon: lon, place: (first["name"] as? String) ?? city)
            }
        }
    }

    private func load(lat: Double, lon: Double, place: String?) async {
        let lat = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), Location.rounded(lat))
        let lon = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), Location.rounded(lon))
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min&hourly=temperature_2m,weather_code,is_day&forecast_hours=8&timezone=auto&forecast_days=4")!
        let forecast = await fetchJSON(url) as? [String: Any]
        guard !Task.isCancelled else { return }
        guard let w = forecast, let cur = w["current"] as? [String: Any], let daily = w["daily"] as? [String: Any] else {
            problem = L("Hava alınamadı")
            return
        }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let times = daily["time"] as? [String] ?? []
        let codes = daily["weather_code"] as? [Int] ?? []
        let his = daily["temperature_2m_max"] as? [Double] ?? []
        let los = daily["temperature_2m_min"] as? [Double] ?? []
        var days: [Day] = []
        for i in 0..<min(times.count, codes.count, his.count, los.count) {
            if let d = f.date(from: times[i]) { days.append(Day(date: d, code: codes[i], hi: his[i], lo: los[i])) }
        }
        var hours: [Hour] = []
        if let h = w["hourly"] as? [String: Any], let ht = h["time"] as? [String] {
            let hf = DateFormatter()
            hf.locale = Locale(identifier: "en_US_POSIX")
            hf.dateFormat = "yyyy-MM-dd'T'HH:mm"
            let hc = h["weather_code"] as? [Int] ?? [], htmp = h["temperature_2m"] as? [Double] ?? [], hd = h["is_day"] as? [Int] ?? []
            for i in 0..<min(ht.count, hc.count, htmp.count) {
                if let d = hf.date(from: ht[i]), d > Date().addingTimeInterval(-1800) {
                    hours.append(Hour(date: d, code: hc[i], temp: htmp[i], isDay: (i < hd.count ? hd[i] : 1) == 1))
                }
            }
        }
        problem = nil
        now = Now(temp: cur["temperature_2m"] as? Double ?? 0, code: cur["weather_code"] as? Int ?? 0,
                  isDay: (cur["is_day"] as? Int ?? 1) == 1, place: place ?? locationName, days: days, hours: Array(hours.prefix(6)))
    }

    static func symbol(_ code: Int, day: Bool = true) -> String {
        switch code {
        case 0: return day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func text(_ code: Int) -> String {
        switch code {
        case 0: return L("Açık")
        case 1, 2: return L("Parçalı bulutlu")
        case 3: return L("Kapalı")
        case 45, 48: return L("Sisli")
        case 51...57: return L("Çiseliyor")
        case 61...67: return L("Yağmurlu")
        case 80...82: return L("Sağanak")
        case 71...77, 85, 86: return L("Karlı")
        case 95...99: return L("Fırtına")
        default: return L("Bulutlu")
        }
    }
}

// MARK: - Piyasa (truncgil, anahtarsız)

enum MarketItem: String, CaseIterable, Identifiable {
    case USD, EUR, GBP, CHF, GRA, CEYREKALTIN, ONS, GUMUS, XU100, DBITCOIN, BRENT

    var id: String { rawValue }

    var title: String {
        switch self {
        case .USD: return L("Dolar")
        case .EUR: return L("Euro")
        case .GBP: return L("Sterlin")
        case .CHF: return L("İsviçre frangı")
        case .GRA: return L("Gram altın")
        case .CEYREKALTIN: return L("Çeyrek altın")
        case .ONS: return L("Ons altın")
        case .GUMUS: return L("Gümüş")
        case .XU100: return L("BIST 100")
        case .DBITCOIN: return L("Bitcoin")
        case .BRENT: return L("Brent petrol")
        }
    }

    func formatted(_ value: Double) -> String {
        let number = String(DayText.money(value).dropFirst())
        switch self {
        case .ONS, .DBITCOIN, .BRENT: return "$" + number
        case .XU100: return number
        default: return "₺" + number
        }
    }
}

@MainActor
final class Market: ObservableObject {
    struct Rate: Decodable, Equatable {
        let value: Double
        let change: Double

        enum CodingKeys: String, CodingKey {
            case value = "Selling"
            case change = "Change"
        }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            value = try fields.decode(Double.self, forKey: .value)
            change = (try? fields.decode(Double.self, forKey: .change)) ?? 0
        }
    }

    static let homeItems: [MarketItem] = [.USD, .EUR, .GRA]
    @Published private(set) var rates: [MarketItem: Rate] = [:]
    @Published private(set) var failed = false
    private var nextRateRequest: TimeInterval = 0

    nonisolated static func parse(_ data: Data) -> [MarketItem: Rate] {
        guard let values = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
        let decoder = JSONDecoder()
        return Dictionary(uniqueKeysWithValues: MarketItem.allCases.compactMap { item in
            guard let fields = values[item.rawValue] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: fields),
                  let rate = try? decoder.decode(Rate.self, from: data) else { return nil }
            return (item, rate)
        })
    }

    /// Kur isteği yalnız kartlardan biri görünürken başlar.
    func watchRates(visible: () -> Bool) async {
        // Deneme modunda refresh() erken döner ve bekleme süresi kurulmaz: döngü ana iş parçacığını kilitlerdi.
        guard MusicDemo.active == nil else { return }
        while !Task.isCancelled && visible() {
            let wait = nextRateRequest - ProcessInfo.processInfo.systemUptime
            if wait > 0 {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                continue
            }
            refresh()
        }
    }

    func refresh(force: Bool = false) {
        guard MusicDemo.active == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now >= nextRateRequest else { return }
        nextRateRequest = now + 300
        // Ana sekmeden Piyasa'ya geçerken aynı isteğin bitmesini bekle.
        Task {
            let url = URL(string: "https://finans.truncgil.com/v4/today.json")!
            let result = try? await URLSession.shared.data(from: url)
            let values: [MarketItem: Rate]
            if let (data, response) = result, (response as? HTTPURLResponse)?.statusCode == 200 {
                values = Self.parse(data)
            } else {
                values = [:]
            }
            failed = values.isEmpty
            if !values.isEmpty { rates = values }
        }
    }
}

// MARK: - Maçlar (SportScore'un herkese açık, anahtarsız API'si)

/// Şart: verinin göründüğü yerde SportScore'a bağlantı (bkz. `SportScoreLink`).
/// Yanıtlar kaynakta 60 sn önbellekli; canlı maç yokken yarım saatte bir bakılır.
@MainActor
final class Matches: ObservableObject {
    struct Side: Equatable { let id: String; let name: String; let abbr: String; let score: String? }
    struct Match: Identifiable, Equatable {
        let id: String
        let date: Date
        let league: String
        var home: Side
        var away: Side
        var state: String      // pre | in | post
        var clock: String
    }
    struct Goal: Equatable { let text: String; let at: Date }

    nonisolated static let presets: [(id: String, name: String)] = [
        ("galatasaray", "Galatasaray"), ("fenerbahce", "Fenerbahçe"), ("besiktas-jk", "Beşiktaş"),
        ("trabzonspor", "Trabzonspor"), ("turkiye", "Türkiye"),
    ]

    /// Kaynağın Türkçe harfsiz ya da uzun yazdığı adlar.
    nonisolated private static let names: [String: (name: String, abbr: String)] = [
        "galatasaray": ("Galatasaray", "GS"), "fenerbahce": ("Fenerbahçe", "FB"), "besiktas-jk": ("Beşiktaş", "BJK"),
        "trabzonspor": ("Trabzonspor", "TS"), "turkiye": ("Türkiye", "TUR"), "istanbul-basaksehir-fk": ("Başakşehir", "IBFK"),
        "caykur-rizespor": ("Rizespor", "RİZ"), "goztepe": ("Göztepe", "GÖZ"), "eyupspor": ("Eyüpspor", "EYP"),
        "kasimpasa": ("Kasımpaşa", "KAS"), "genclerbirligi-sk": ("Gençlerbirliği", "GEN"),
        "gaziantep-futbol-kulubu": ("Gaziantep FK", "GFK"), "corum-belediyespor": ("Çorum FK", "ÇOR"),
        "eskisehirspor": ("Eskişehirspor", "ESK"), "musspor": ("Muşspor", "MUŞ"), "sebat-genclikspor": ("Sebat Gençlikspor", "SEB"),
    ]

    @Published private(set) var list: [Match] = []
    @Published private(set) var goal: Goal?
    /// Kaynak cevap vermedi (kartta "alınamadı" yazar, "maç yok" demez).
    @Published private(set) var failed = false

    var teams: () -> [String] = { [] }
    private var timer: Timer?
    private var lastSchedule = Date.distantPast
    private var lastTeams: [String] = []
    nonisolated private static let base = "https://sportscore.com/api/v1"

    init() {
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    var live: Match? { list.first { $0.state == "in" } }

    /// Geliştirme önizlemesi: sahte bir canlı maç.
    func previewLive() {
        list = [Match(id: "onizle", date: Date(), league: "",
                      home: Side(id: "galatasaray", name: "Galatasaray", abbr: "GS", score: "2"),
                      away: Side(id: "fenerbahce", name: "Fenerbahçe", abbr: "FB", score: "1"),
                      state: "in", clock: "67'")]
    }
    var next: Match? { list.filter { $0.state == "pre" && $0.date > Date() }.min { $0.date < $1.date } }
    var today: [Match] { list.filter { Calendar.current.isDateInToday($0.date) } }

    func tick() {
        guard !MusicDemo.match else { return }
        let ids = teams()
        if ids != lastTeams || Date().timeIntervalSince(lastSchedule) > 30 * 60 {
            lastTeams = ids
            lastSchedule = Date()
            Task { await loadSchedules(ids) }
            return
        }
        let now = Date()
        guard list.contains(where: { $0.state != "post" && now >= $0.date.addingTimeInterval(-60) && now <= $0.date.addingTimeInterval(3.5 * 3600) }) else { return }
        Task { await refreshLive() }
    }

    private func loadSchedules(_ ids: [String]) async {
        guard !ids.isEmpty else { list = []; failed = false; return }
        var fresh: [String: Match] = [:]
        var anyOK = false
        // Sırayla: ücretsiz kaynağa aynı anda yüklenme.
        for id in ids {
            guard let d = await fetchJSON(URL(string: "\(Self.base)/team/?sport=football&slug=\(id)&src=cubby")!) as? [String: Any] else { continue }
            anyOK = true
            if let t = d["team"] as? [String: Any], let logo = t["logo"] as? String { TeamLogos.shared.register(id, logo) }
            for m in (d["matches"] as? [[String: Any]] ?? []).compactMap(parse) { fresh[m.id] = m }
        }
        guard ids == lastTeams else { return }
        failed = !anyOK
        // Bağlantı koptuysa eldeki fikstürü silme; birkaç dakika sonra yeniden dene.
        guard anyOK else { lastSchedule = Date().addingTimeInterval(-25 * 60); return }
        let horizon = Date().addingTimeInterval(10 * 86400), past = Date().addingTimeInterval(-6 * 3600)
        apply(fresh.values.filter { $0.date < horizon && $0.date > past }.sorted { $0.date < $1.date })
    }

    /// Süren bütün maçlar tek istekte gelir; bizimkiler ayıklanır.
    private func refreshLive() async {
        guard let d = await fetchJSON(URL(string: "\(Self.base)/football/live/?src=cubby")!) as? [String: Any],
              let raw = d["matches"] as? [[String: Any]] else { return }
        let now = raw.compactMap(parse)
        let vanished = list.contains { m in m.state == "in" && !now.contains { $0.id == m.id } }
        apply(list.map { m in now.first { $0.id == m.id } ?? m })
        // Canlı listeden düştü: bitti. Son skoru fikstürden al.
        if vanished { lastSchedule = Date(); await loadSchedules(lastTeams) }
    }

    private func apply(_ new: [Match]) {
        for m in new where m.state == "in" {
            guard let old = list.first(where: { $0.id == m.id }) else { continue }
            if let g = Self.goalText(old: old, new: m) { goal = Goal(text: g, at: Date()) }
        }
        if new != list { list = new }
    }

    /// Skor arttıysa gol yazısı. Gol iptalinde (skor düşünce) ya da maça ortasında bağlanınca susar.
    nonisolated static func goalText(old: Match, new: Match) -> String? {
        for (o, n) in [(old.home, new.home), (old.away, new.away)] {
            let before = old.state == "pre" ? 0 : Int(o.score ?? "") ?? Int.max
            if let s = Int(n.score ?? ""), s > before {
                return "GOL! \(n.name) · \(new.home.score ?? "0")-\(new.away.score ?? "0")"
            }
        }
        return nil
    }

    private func parse(_ e: [String: Any]) -> Match? {
        guard let m = Self.match(from: e) else { return nil }
        for (id, key) in [(m.home.id, "home_logo"), (m.away.id, "away_logo")] {
            if let logo = e[key] as? String { TeamLogos.shared.register(id, logo) }
        }
        return m
    }

    nonisolated static func match(from e: [String: Any]) -> Match? {
        guard let url = e["url"] as? String, let t = e["time"] as? String, let date = ISO8601DateFormatter().date(from: t) else { return nil }
        let state: String
        switch e["status"] as? String {
        case "live": state = "in"
        case "finished": state = "post"
        default: state = "pre"
        }
        func side(_ k: String) -> Side? {
            guard let raw = e[k] as? String, let slug = e["\(k)_slug"] as? String else { return nil }
            let known = names[slug]
            return Side(id: slug, name: known?.name ?? raw, abbr: known?.abbr ?? String(raw.filter(\.isLetter).prefix(3)).uppercased(),
                        score: state == "pre" ? nil : e["\(k)_score"] as? String)
        }
        guard let home = side("home"), let away = side("away") else { return nil }
        let min = e["live_minute"] as? String ?? ""
        return Match(id: url, date: date, league: e["competition"] as? String ?? "", home: home, away: away, state: state,
                     clock: min == "HT" ? L("Devre arası") : (min.isEmpty ? "" : "\(min)'"))
    }
}

// MARK: - Günün şiiri (Masa'dan, kamu malı) ve günün kelimesi (VibeOS)

struct Poem: Equatable { let author: String; let lines: [String] }
struct Word: Equatable { let word: String; let kind: String; let meaning: String; let example: String }

@MainActor
final class Daily: ObservableObject {
    @Published private(set) var poem: Poem?
    @Published private(set) var word: Word?
    private var poems: [Poem] = []
    private var words: [Word] = []

    init() {
        if let url = resourceURL("siirler", "json"),
           let d = try? Data(contentsOf: url),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let list = j["poems"] as? [[String: Any]] {
            poems = list.compactMap { p in
                guard let l = p["l"] as? [String], !l.isEmpty else { return nil }
                return Poem(author: (p["a"] as? String) ?? "", lines: l)
            }
        }
        if let url = resourceURL("kelimeler", "json"),
           let d = try? Data(contentsOf: url),
           let list = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
            words = list.compactMap { w in
                guard let k = w["k"] as? String else { return nil }
                return Word(word: k, kind: (w["t"] as? String) ?? "", meaning: (w["a"] as? String) ?? "", example: (w["o"] as? String) ?? "")
            }
        }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        if !poems.isEmpty { poem = poems[day % poems.count] }
        if !words.isEmpty { word = words[day % words.count] }
    }

    func anotherPoem() { if let p = poems.randomElement() { poem = p } }
    func anotherWord() { if let w = words.randomElement() { word = w } }
}
