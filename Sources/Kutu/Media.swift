import AppKit
import CryptoKit
import ImageIO

enum MusicDemo {
    case rap, rock

    static let active = from(ProcessInfo.processInfo.arguments)
    static let match = ProcessInfo.processInfo.arguments.contains("--test-mac")

    static func from(_ arguments: [String]) -> Self? {
        if arguments.contains("--test-muzik-rock") { return .rock }
        if arguments.contains("--test-muzik") || arguments.contains("--test-mac") { return .rap }
        return nil
    }
}

struct Track: Equatable {
    enum Source: String { case spotify, music }
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var source: Source
    var genre: String? = nil

    struct Identity: Equatable {
        let source: Source
        let artist: String
        let title: String
    }

    var identity: Identity { Identity(source: source, artist: artist, title: title) }

    var appName: String { source == .spotify ? "Spotify" : "Music" }
    var bundleID: String { source == .spotify ? "com.spotify.client" : "com.apple.Music" }
}

struct LyricLine: Equatable, Codable {
    var time: Double
    var text: String
}

/// Şu an çalan şarkı. Spotify ve Apple Music'in kendi yayınladığı bildirimleri dinler
/// Kontrol, kapak ve çaların bildirmediği sarma işlemleri için AppleScript kullanır.
@MainActor
final class NowPlaying: ObservableObject {
    private(set) var stoppedArtwork: NSImage?
    private(set) var stoppedArtworkTint: ArtworkTint?
    private(set) var stoppedPosition: Double = 0
    @Published private(set) var track: Track?
    @Published private(set) var playing = false
    @Published private(set) var artwork: NSImage?
    @Published private(set) var dominantArtworkTint: ArtworkTint?
    var artworkTint: ArtworkTint { dominantArtworkTint ?? .fallback }
    @Published private(set) var lyrics: [LyricLine] = []

    private(set) var positionAt: Double = 0
    @Published private(set) var positionDate = Date()
    private var playbackRevision = 0
    private var trackRevision = 0
    private var positionRequest: Int?
    private var artKey: Track.Identity?
    private var artRequest: Task<Void, Never>?
    private let demo: Bool
    private var playbackObservers: [NSObjectProtocol] = []
    private var quitObserver: NSObjectProtocol?
    private var genresEnabled = false
    private var genreCache: [GenreEntry]?
    private var genreTask: Task<Void, Never>?
    private var genreAttempt: Track.Identity?
    private var lastGenreRequest: ContinuousClock.Instant?
    private var lyricKey = ""
    let meetingMusic = MeetingMusic()

    var position: Double {
        guard let t = track else { return 0 }
        let p = playing ? positionAt + Date().timeIntervalSince(positionDate) : positionAt
        return t.duration > 0 ? min(p, t.duration) : p
    }

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        let example = MusicDemo.from(arguments)
        demo = example != nil
        if let example {
            showDemo(example, second: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.showDemo(example, second: true)
            }
            return
        }
        let dnc = DistributedNotificationCenter.default()
        playbackObservers.append(dnc.addObserver(forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [weak self] n in
            let info = n.userInfo ?? [:]
            MainActor.assumeIsolated { self?.handle(info, source: .spotify) }
        })
        playbackObservers.append(dnc.addObserver(forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main) { [weak self] n in
            let info = n.userInfo ?? [:]
            MainActor.assumeIsolated { self?.handle(info, source: .music) }
        })
        quitObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, let track = self.track, track.bundleID == app?.bundleIdentifier else { return }
                self.clear()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            MainActor.assumeIsolated { self?.pollRunningPlayers() }
        }
    }

    deinit {
        for observer in playbackObservers { DistributedNotificationCenter.default().removeObserver(observer) }
        if let quitObserver { NSWorkspace.shared.notificationCenter.removeObserver(quitObserver) }
        genreTask?.cancel()
        artRequest?.cancel()
    }

    // MARK: Bildirimler

    private func handle(_ info: [AnyHashable: Any], source: Track.Source) {
        playbackRevision += 1
        let state = (info["Player State"] as? String) ?? ""
        if state == "Stopped" {
            if track?.source == source { clear() }
            return
        }
        // Başka bir kaynak çalarken duraklayan kaynak ekranı ele geçirmesin.
        if let t = track, t.source != source, playing, state != "Playing" { return }

        let title = (info["Name"] as? String) ?? ""
        let artist = (info["Artist"] as? String) ?? ""
        let album = (info["Album"] as? String) ?? ""
        let durMs = (info["Duration"] as? Double) ?? (info["Total Time"] as? Double)
        let reported = info["Playback Position"] as? Double
        let previousPosition = position
        if let track, track.source == source {
            meetingMusic.playbackChanged(
                state: state,
                matchesTrack: title.isEmpty || (track.title == title && track.artist == artist),
                positionChanged: reported.map { abs($0 - previousPosition) > 1.5 } ?? false
            )
        } else if state == "Playing" {
            meetingMusic.invalidate()
        }
        guard !title.isEmpty else {
            if track?.source == source {
                if state == "Playing" || state == "Paused" {
                    positionAt = reported ?? previousPosition
                    positionDate = Date()
                    playing = state == "Playing"
                    updateGenre()
                } else if let reported {
                    positionAt = reported
                    positionDate = Date()
                }
            }
            return
        }

        let genre = source == .music ? (info["Genre"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        var t = Track(title: title, artist: artist, album: album, duration: (durMs ?? 0) / 1000, source: source,
                      genre: genre?.isEmpty == false ? genre : nil)
        if durMs == nil, let track, track.identity == t.identity { t.duration = track.duration }
        let changed = updateTrack(t)
        positionAt = reported ?? (changed ? 0 : previousPosition)
        positionDate = Date()
        if state == "Playing" || state == "Paused" { playing = state == "Playing" }
        else if changed { playing = false }
        if reported == nil { refreshPosition() }
        if changed {
            loadArtwork()
            loadLyrics()
        }
        updateGenre()
    }

    @discardableResult
    private func updateTrack(_ incoming: Track) -> Bool {
        let changed = track?.identity != incoming.identity
        var next = incoming
        if changed {
            trackRevision += 1
            cancelGenreLookup()
        } else if next.genre == nil { next.genre = track?.genre }
        if next != track { track = next }
        return changed
    }

    private func clear() {
        meetingMusic.invalidate()
        trackRevision += 1
        stoppedArtwork = artwork
        stoppedArtworkTint = dominantArtworkTint
        stoppedPosition = position
        track = nil
        playing = false
        artwork = nil
        lyrics = []
        dominantArtworkTint = nil
        artKey = nil
        artRequest?.cancel()
        cancelGenreLookup()
        lyricKey = ""
    }

    /// Uygulama açılışında çalan bir şey varsa yakala.
    /// Açılışta çalan şarkıyı sorar. Çalar o an cevap vermezse (meşgul, zaman aşımı) iki kez daha dener; yoksa bir sonraki bildirime kadar müzik görünmez.
    private func pollRunningPlayers(attempt: Int = 0) {
        guard track == nil else { return }
        let revision = playbackRevision
        Task { [weak self] in
            guard let self else { return }
            var unanswered = false
            defer {
                if unanswered, attempt < 2, track == nil, playbackRevision == revision {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                        MainActor.assumeIsolated { self?.pollRunningPlayers(attempt: attempt + 1) }
                    }
                }
            }
            for source in [Track.Source.spotify, .music] {
                let id = source == .spotify ? "com.spotify.client" : "com.apple.Music"
                guard !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty else { continue }
                let app = source == .spotify ? "Spotify" : "Music"
                let durExpr = source == .spotify ? "(duration of t) / 1000" : "duration of t"
                let genreExpr = source == .music ? " & linefeed & (genre of t)" : ""
                let script = """
                tell application "\(app)"
                  set s to player state as string
                  if s is "stopped" then return s
                  set t to current track
                  return s & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (player position as string) & linefeed & ((\(durExpr)) as string)\(genreExpr)
                end tell
                """
                let out = await MediaScript.run(script)
                guard playbackRevision == revision else { return }
                if out == nil { unanswered = true }
                // Çalar cevap verdiyse açıktır; burada çalışan uygulama listesine yeniden bakmak açılışta bazen boş döner ve şarkı hiç görünmez.
                guard let out, out != "stopped" else { continue }
                let p = out.components(separatedBy: "\n")
                guard p.count >= 6 else { continue }
                let genre = p.count > 6 ? p[6].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                let t = Track(title: p[1], artist: p[2], album: p[3], duration: Self.num(p[5]), source: source,
                              genre: genre.isEmpty ? nil : genre)
                updateTrack(t)
                playing = p[0] == "playing"
                positionAt = Self.num(p[4])
                positionDate = Date()
                loadArtwork()
                loadLyrics()
                updateGenre()
                if playing { return }
            }
        }
    }

    func refreshPosition(ifDriftExceeds tolerance: Double = 0) {
        guard let t = track, isRunning(t), positionRequest != trackRevision else { return }
        let revision = trackRevision, previousDate = positionDate
        positionRequest = revision
        Task { [weak self] in
            let output = await MediaScript.run("tell application \"\(t.appName)\" to player position as string")
            guard let self, self.positionRequest == revision else { return }
            self.positionRequest = nil
            guard let output, self.trackRevision == revision, self.positionDate == previousDate else { return }
            let reported = Self.num(output)
            guard tolerance == 0 || abs(self.position - reported) > tolerance else { return }
            self.positionAt = reported
            self.positionDate = Date()
        }
    }

    // MARK: Kontrol

    func playPause() { command("playpause") }
    func next() { command("next track") }
    func previous() { command("previous track") }

    private func command(_ c: String) {
        guard !demo, let t = track, isRunning(t) else { return }
        meetingMusic.invalidate()
        let revision = trackRevision, playback = playbackRevision
        Task { [weak self] in
            let result = await MediaScript.run("tell application \"\(t.appName)\" to \(c)")
            guard result != nil, c == "playpause", let self,
                  self.trackRevision == revision, self.playbackRevision == playback else { return }
            self.positionAt = self.position
            self.positionDate = Date()
            self.playing.toggle()
            self.updateGenre()
        }
    }

    func rewindTenSeconds() {
        guard !demo, let t = track, isRunning(t) else { return }
        meetingMusic.invalidate()
        let revision = trackRevision
        Task { [weak self] in
            guard let position = await MediaScript.rewindTenSeconds(t),
                  let self, trackRevision == revision else { return }
            positionAt = position
            positionDate = Date()
        }
    }

    func meetingCommand(track t: Track, pausedAt: Double?) async -> Double? {
        guard !demo, track?.identity == t.identity, isRunning(t) else { return nil }
        let revision = trackRevision, playback = playbackRevision
        guard let position = await MediaScript.meetingPlayback(t, pausedAt: pausedAt),
              trackRevision == revision else { return nil }
        if playbackRevision == playback {
            positionAt = position
            positionDate = Date()
            playing = pausedAt != nil
        }
        return position
    }

    var rhythmProcess: pid_t? {
        guard !demo, let track else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: track.bundleID).first?.processIdentifier
    }

    func openApp(for selectedTrack: Track? = nil) {
        guard !demo, let t = selectedTrack ?? track,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: t.bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    private func isRunning(_ t: Track) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: t.bundleID).isEmpty
    }

    private static func num(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0
    }

    // MARK: Kapak

    private func loadArtwork() {
        guard let t = track, isRunning(t), t.identity != artKey else { return }
        let key = t.identity
        artKey = key
        artRequest?.cancel()
        artwork = nil
        dominantArtworkTint = nil
        let revision = trackRevision
        artRequest = Task { [weak self] in
            let data: Data?
            switch t.source {
            case .music:
                data = await MediaScript.artwork(from: "tell application \"Music\" to get raw data of artwork 1 of current track")
            case .spotify:
                let value = await MediaScript.run("tell application \"Spotify\" to artwork url of current track")
                guard !Task.isCancelled, let value, let url = URL(string: value) else { return }
                data = (try? await URLSession.shared.data(from: url))?.0
            }
            guard !Task.isCancelled, let self, self.trackRevision == revision, let data else { return }
            self.setArtwork(data, for: key)
        }
    }

    private func setArtwork(_ data: Data, for key: Track.Identity) {
        guard key == artKey, let image = NSImage(data: data) else { return }
        artwork = image
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let tint = ArtworkTint.dominant(in: data)
            DispatchQueue.main.async { [weak self] in
                guard self?.artKey == key else { return }
                self?.dominantArtworkTint = tint
            }
        }
    }

    private func showDemo(_ example: MusicDemo, second: Bool) {
        let rock = example == .rock
        // KUTU_DEMO_SARKI="Ad|Sanatçı": tanıtım filminde arkada çalan şarkı görünsün diye (yalnız deneme modu).
        let custom = ProcessInfo.processInfo.environment["KUTU_DEMO_SARKI"]?.split(separator: "|").map(String.init)
        let t = Track(title: custom?.first ?? (second ? L("Şehir Işıkları") : L("Gece Yürüyüşü")), artist: custom?.last ?? L("Cubby Örnek Sanatçı"),
                      album: "", duration: 200, source: .spotify, genre: rock ? "Rock" : "Turkish Hip-Hop/Rap")
        positionAt = 0
        positionDate = Date()
        playing = true
        artKey = t.identity
        dominantArtworkTint = nil
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 96, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)
        if let bitmap {
            for y in 0..<96 {
                for x in 0..<96 {
                    let hue = (rock ? 0.99 : 0.78) + Double((x + y) % 96) / 480 + (second ? 0.12 : 0)
                    let light = (x - 48) * (x - 48) + (y - 48) * (y - 48) < 28 * 28 ? 0.95 : 0.52
                    bitmap.setColor(NSColor(calibratedHue: hue.truncatingRemainder(dividingBy: 1),
                                            saturation: 0.82, brightness: light, alpha: 1), atX: x, y: y)
                }
            }
            if let png = bitmap.representation(using: .png, properties: [:]) { setArtwork(png, for: t.identity) }
        }
        updateTrack(t)
    }

    // MARK: Spotify türü

    private struct GenreEntry: Codable {
        let key: String
        let genre: String?
    }

    private static let genreCacheKey = "muzikTuruOnbellek"

    func configureGenreLookup(enabled: Bool) {
        guard enabled != genresEnabled else { return }
        genresEnabled = enabled
        updateGenre()
    }

    private func cancelGenreLookup() {
        genreTask?.cancel()
        genreTask = nil
        genreAttempt = nil
    }

    private func updateGenre() {
        guard !demo, genresEnabled, playing, let track, track.source == .spotify,
              track.genre == nil, !track.artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            cancelGenreLookup()
            return
        }
        let song = track.identity
        guard genreAttempt != song else { return }
        cancelGenreLookup()
        genreAttempt = song

        if genreCache == nil {
            genreCache = UserDefaults.standard.data(forKey: Self.genreCacheKey)
                .flatMap { try? JSONDecoder().decode([GenreEntry].self, from: $0) }
                .map { Array($0.suffix(500)) } ?? []
        }
        let keyData = Data("\(Self.fold(track.artist))\u{0}\(Self.fold(track.title))".utf8)
        let cacheKey = SHA256.hash(data: keyData).map { String(format: "%02x", $0) }.joined()
        if let cached = genreCache?.first(where: { $0.key == cacheKey }) {
            setGenre(cached.genre, for: song)
            return
        }

        let clock = ContinuousClock()
        genreTask = Task { [weak self] in
            if let deadline = self?.lastGenreRequest?.advanced(by: .seconds(3)) {
                try? await clock.sleep(until: deadline)
            }
            guard !Task.isCancelled, self?.genresEnabled == true else { return }
            var search = URLComponents()
            search.scheme = "https"
            search.host = "itunes.apple.com"
            search.path = "/search"
            search.queryItems = [
                URLQueryItem(name: "term", value: "\(song.artist) \(song.title)"),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "limit", value: "5"),
                URLQueryItem(name: "country", value: Locale.current.region?.identifier.lowercased() ?? "us"),
            ]
            guard let url = search.url else { return }
            self?.lastGenreRequest = clock.now
            let request = URLRequest(url: url, timeoutInterval: 8)
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  !Task.isCancelled, let self, self.genreAttempt == song,
                  let reply = try? JSONDecoder().decode(SearchReply.self, from: data) else { return }
            let genre = reply.genre(for: song.artist)
            self.genreCache?.append(GenreEntry(key: cacheKey, genre: genre))
            if let count = self.genreCache?.count, count > 500 { self.genreCache?.removeFirst(count - 500) }
            if let data = try? JSONEncoder().encode(self.genreCache) {
                UserDefaults.standard.set(data, forKey: Self.genreCacheKey)
            }
            self.setGenre(genre, for: song)
        }
    }

    private func setGenre(_ genre: String?, for song: Track.Identity) {
        guard var current = track, current.identity == song, current.genre != genre else { return }
        current.genre = genre
        track = current
    }

    nonisolated private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "ı", with: "i")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct SearchReply: Decodable {
        struct Song: Decodable {
            let artistName: String?
            let primaryGenreName: String?
        }

        let results: [Song]

        func genre(for artist: String) -> String? {
            let wanted = NowPlaying.fold(artist)
            guard !wanted.isEmpty else { return nil }
            let matches = results.compactMap { song -> (name: String, genre: String)? in
                guard let name = song.artistName.map(NowPlaying.fold), !name.isEmpty,
                      let genre = song.primaryGenreName, !genre.isEmpty,
                      name.contains(wanted) || wanted.contains(name) else { return nil }
                return (name, genre)
            }
            return matches.first { $0.name == wanted }?.genre ?? matches.first?.genre
        }
    }

    // MARK: Şarkı sözü (LRCLIB, zaman damgalı)

    private func loadLyrics() {
        guard let t = track else { return }
        let key = "\(t.artist)|\(t.title)".lowercased()
        guard key != lyricKey else { return }
        lyricKey = key
        lyrics = []

        let cache = Self.lyricsCacheURL(key)
        if let d = try? Data(contentsOf: cache), let lines = try? JSONDecoder().decode([LyricLine].self, from: d) {
            lyrics = lines
            return
        }
        Task { [weak self] in
            let lines = await Self.fetchLyrics(t)
            if let d = try? JSONEncoder().encode(lines) { try? d.write(to: cache, options: .atomic) }
            await MainActor.run {
                if self?.lyricKey == key { self?.lyrics = lines }
            }
        }
    }

    func currentLyric(at time: Double) -> String? {
        guard !lyrics.isEmpty else { return nil }
        var last: LyricLine?
        for l in lyrics {
            if l.time <= time + 0.25 { last = l } else { break }
        }
        return last?.text
    }

    private static func lyricsCacheURL(_ key: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("sozler", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let h = SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent(h + ".json")
    }

    private static func fetchLyrics(_ t: Track) async -> [LyricLine] {
        func request(_ path: String, _ items: [URLQueryItem]) async -> Any? {
            var c = URLComponents(string: "https://lrclib.net/api/" + path)!
            c.queryItems = items
            guard let url = c.url else { return nil }
            var r = URLRequest(url: url, timeoutInterval: 8)
            r.setValue("Cubby/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
            guard let (d, resp) = try? await URLSession.shared.data(for: r),
                  (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try? JSONSerialization.jsonObject(with: d)
        }
        var items = [URLQueryItem(name: "artist_name", value: t.artist), URLQueryItem(name: "track_name", value: t.title)]
        if t.duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(t.duration.rounded())))) }
        var synced = (await request("get", items) as? [String: Any])?["syncedLyrics"] as? String
        if synced == nil, let list = await request("search", [URLQueryItem(name: "q", value: "\(t.artist) \(t.title)")]) as? [[String: Any]] {
            synced = list.lazy.compactMap { $0["syncedLyrics"] as? String }.first
        }
        return parseLRC(synced ?? "")
    }

    static func parseLRC(_ s: String) -> [LyricLine] {
        var out: [LyricLine] = []
        let re = try! NSRegularExpression(pattern: #"^\[(\d+):(\d+(?:[.,]\d+)?)\](.*)$"#)
        for raw in s.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let ns = line as NSString
            guard let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let sec = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ",", with: ".")) ?? 0
            let text = ns.substring(with: m.range(at: 3)).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { out.append(LyricLine(time: min * 60 + sec, text: text)) }
        }
        return out.sorted { $0.time < $1.time }
    }
}


struct ArtworkTint: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    static let fallback = ArtworkTint(red: 0.65, green: 0.60, blue: 0.96)

    static func dominant(in data: Data) -> Self? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 32,
              ] as CFDictionary),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        var buckets: [Int: (weight: Double, count: Double, red: Double, green: Double, blue: Double)] = [:]
        for i in stride(from: 0, to: image.width * image.height * 4, by: 4) {
            let alpha = Double(bytes[i + 3])
            guard alpha > 127 else { continue }
            let r = Double(bytes[i]) / alpha, g = Double(bytes[i + 1]) / alpha, b = Double(bytes[i + 2]) / alpha
            let value = max(r, g, b), chroma = value - min(r, g, b)
            let key = Int(r * 7) * 64 + Int(g * 7) * 8 + Int(b * 7)
            var bucket = buckets[key] ?? (0, 0, 0, 0, 0)
            bucket.weight += 0.03 + chroma * (0.5 + value)
            bucket.count += 1
            bucket.red += r
            bucket.green += g
            bucket.blue += b
            buckets[key] = bucket
        }
        guard let best = buckets.values.max(by: { $0.weight < $1.weight }) else { return nil }
        let light = max(0, 0.65 - max(best.red, best.green, best.blue) / best.count)
        return ArtworkTint(red: best.red / best.count + light, green: best.green / best.count + light,
                           blue: best.blue / best.count + light)
    }

    var cgColor: CGColor { CGColor(red: red, green: green, blue: blue, alpha: 1) }
}
