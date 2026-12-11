import AVFoundation
import Combine
import Foundation

struct RadioStation: Codable, Equatable, Identifiable {
    let id: UUID
    let name: String
    let stream: URL
}

enum RadioDirectory {
    static let userAgent = "Cubby/1.0"

    private struct Result: Decodable {
        let stationuuid: String?
        let name: String?
        let url_resolved: String?
        let url: String?
    }

    static func stations(from data: Data) throws -> [RadioStation] {
        try decode(data).stations
    }

    private static func decode(_ data: Data) throws -> (stations: [RadioStation], count: Int) {
        let rows = try JSONDecoder().decode([Result].self, from: data)
        var seen: Set<UUID> = []
        let stations = rows.compactMap { row -> RadioStation? in
            guard let id = row.stationuuid.flatMap(UUID.init(uuidString:)),
                  let name = row.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty,
                  let stream = (row.url_resolved.flatMap { $0.isEmpty ? nil : $0 } ?? row.url).flatMap(URL.init(string:)),
                  isHTTPS(stream), seen.insert(id).inserted else { return nil }
            return RadioStation(id: id, name: name, stream: stream)
        }
        return (Array(stations.prefix(30)), rows.count)
    }

    static func isHTTPS(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false && url.user == nil && url.password == nil
    }

    static func request(host: String, country: String, query: String, offset: Int) -> URLRequest? {
        var url = URLComponents()
        url.scheme = "https"
        url.host = host
        url.path = "/json/stations/search"
        url.queryItems = [
            .init(name: "countrycode", value: country), .init(name: "order", value: "clickcount"),
            .init(name: "reverse", value: "true"), .init(name: "hidebroken", value: "true"),
            .init(name: "is_https", value: "true"), .init(name: "limit", value: "30"),
            .init(name: "offset", value: String(offset))
        ]
        if !query.isEmpty { url.queryItems?.append(.init(name: "name", value: query)) }
        guard let address = url.url else { return nil }
        var request = URLRequest(url: address, timeoutInterval: 8)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    static func load(country: String, query: String) async throws -> [RadioStation] {
        // API kökü belgeleri sunar. İstekler belgelenen HTTPS aynalarına gider.
        for host in ["de1.api.radio-browser.info", "nl1.api.radio-browser.info"] {
            do {
                var results: [RadioStation] = []
                for offset in stride(from: 0, to: 120, by: 30) {
                    guard let request = request(host: host, country: country, query: query, offset: offset) else { break }
                    let (data, response) = try await URLSession.shared.data(for: request, delegate: HTTPSRedirects())
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                    let page = try decode(data)
                    let ids = Set(results.map(\.id))
                    results.append(contentsOf: page.stations.filter { !ids.contains($0.id) })
                    // HTTPS'ye yönlenmeyen kayıtlar elenince bir sonraki sayfaya geç.
                    if results.count >= 30 || page.count < 30 { break }
                }
                return Array(results.prefix(30))
            } catch {
                try Task.checkCancellation()
            }
        }
        throw URLError(.cannotConnectToHost)
    }

    private final class HTTPSRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            guard let url = request.url, RadioDirectory.isHTTPS(url) else { completionHandler(nil); return }
            completionHandler(request)
        }
    }
}

@MainActor
final class Radio: ObservableObject {
    @Published private(set) var current: RadioStation?
    @Published private(set) var playing = false
    @Published private(set) var playbackFailed = false
    @Published private(set) var favorites: [RadioStation] = {
        guard let data = UserDefaults.standard.data(forKey: "radyoFavorileri"),
              let saved = try? JSONDecoder().decode([RadioStation].self, from: data) else { return [] }
        return saved.filter { RadioDirectory.isHTTPS($0.stream) }
    }()
    @Published var volume = UserDefaults.standard.object(forKey: "radyoSesi") as? Double ?? 0.6 {
        didSet {
            player?.volume = Float(volume)
            UserDefaults.standard.set(volume, forKey: "radyoSesi")
        }
    }

    private var player: AVPlayer?
    private var control: NSKeyValueObservation?
    private var itemStatus: NSKeyValueObservation?
    private var terminalEvents = Set<AnyCancellable>()

    func play(_ station: RadioStation) {
        guard RadioDirectory.isHTTPS(station.stream) else { return }
        stop()
        let asset = AVURLAsset(url: station.stream, options: [
            AVURLAssetHTTPUserAgentKey: RadioDirectory.userAgent,
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidRemoteReferenceToLocal.rawValue
        ])
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        player.volume = Float(volume)
        self.player = player
        current = station
        control = player.observe(\.timeControlStatus, options: [.new]) { [weak self, weak player] _, _ in
            DispatchQueue.main.async {
                guard let self, let player, self.player === player else { return }
                self.playing = player.timeControlStatus == .playing
            }
        }
        itemStatus = item.observe(\.status, options: [.new]) { [weak self, weak item] _, _ in
            DispatchQueue.main.async {
                guard let self, let item, self.player?.currentItem === item, item.status == .failed else { return }
                self.stop()
                self.playbackFailed = true
            }
        }
        for name in [AVPlayerItem.failedToPlayToEndTimeNotification, AVPlayerItem.didPlayToEndTimeNotification] {
            NotificationCenter.default.publisher(for: name, object: item).receive(on: DispatchQueue.main)
                .sink { [weak self, weak item] _ in
                    guard let self, let item, self.player?.currentItem === item else { return }
                    self.stop()
                    self.playbackFailed = name == AVPlayerItem.failedToPlayToEndTimeNotification
                }
                .store(in: &terminalEvents)
        }
        player.play()
    }

    func stop() {
        control = nil
        itemStatus = nil
        terminalEvents.removeAll()
        player?.pause()
        player = nil
        current = nil
        playing = false
        playbackFailed = false
    }

    func toggleFavorite(_ station: RadioStation) {
        if let index = favorites.firstIndex(where: { $0.id == station.id }) {
            favorites.remove(at: index)
        } else {
            favorites.append(station)
        }
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: "radyoFavorileri")
        }
    }
}
