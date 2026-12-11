import AppKit
import Combine
import CoreServices

@MainActor
final class SteamDownloads: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id: String
        let name: String
        let fraction: Double
        let paused: Bool
        let speed: Double?
        let remaining: TimeInterval?

        var status: String {
            if paused { return L("Duraklatıldı") }
            let rate = speed.map { L("%@/sn", ByteCountFormatter.string(fromByteCount: Int64(clamping: UInt64(min($0, Double(Int64.max)))), countStyle: .file)) }
            let eta = remaining.flatMap { Self.duration.string(from: $0) }.map { L("%@ kaldı", $0) }
            return ([pct(Int(fraction * 100))] + [rate, eta].compactMap { $0 }).joined(separator: " · ")
        }

        private static let duration: DateComponentsFormatter = {
            let formatter = DateComponentsFormatter()
            formatter.allowedUnits = [.hour, .minute, .second]
            formatter.unitsStyle = .abbreviated
            formatter.maximumUnitCount = 2
            return formatter
        }()
    }

    @Published private(set) var items: [Item] = []
    var onDone: ((String) -> Void)?

    private let base = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Steam/steamapps", isDirectory: true)
    private var foldersFile: URL { base.appendingPathComponent("libraryfolders.vdf") }
    private var libraries: Set<URL> = []
    private var watched: Set<URL> = []
    private var stream: FSEventStreamRef?
    private var volumeEvents = Set<AnyCancellable>()
    private var manifests: [URL: SteamManifest] = [:]
    private var rates: [URL: SteamDownloadRate] = [:]
    private var updatedAt: [URL: TimeInterval] = [:]
    private var expiry: Task<Void, Never>?

    func setEnabled(_ enabled: Bool) {
        let running = !volumeEvents.isEmpty
        guard enabled != running else { return }
        guard enabled else {
            stopStream()
            volumeEvents.removeAll()
            libraries.removeAll()
            manifests.removeAll()
            rates.removeAll()
            updatedAt.removeAll()
            publish()
            return
        }
        guard FileManager.default.fileExists(atPath: foldersFile.path) else { return }
        reloadLibraries()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            center.publisher(for: name).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.reloadLibraries() }.store(in: &volumeEvents)
        }
    }

    private func stopStream() {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        stream = nil
        watched.removeAll()
    }

    private func reloadLibraries() {
        if let text = try? String(contentsOf: foldersFile, encoding: .utf8),
           let roots = try? SteamManifest.libraryRoots(source: text) {
            libraries = Set(roots.map { $0.appendingPathComponent("steamapps", isDirectory: true).standardizedFileURL })
        }
        libraries.insert(base)
        let paths = libraries.filter { FileManager.default.fileExists(atPath: $0.path) }
        if paths != watched {
            stopStream()
            if !paths.isEmpty { startStream(paths) }
        }
        var found: Set<URL> = []
        for path in paths {
            guard let files = try? FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil) else {
                found.formUnion(manifests.keys.filter { $0.deletingLastPathComponent().path == path.path })
                continue
            }
            found.formUnion(files.filter(Self.isManifest))
        }
        for url in Array(manifests.keys) where !found.contains(url) { forget(url) }
        refresh(found)
    }

    private func startStream(_ paths: Set<URL>) {
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let owner = Unmanaged<SteamDownloads>.fromOpaque(info).takeUnretainedValue()
            let files = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as NSArray
            let changes = (files as? [String]) ?? []
            let reloadMask = UInt32(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
            let reload = UnsafeBufferPointer(start: flags, count: count).contains { $0 & reloadMask != 0 }
            MainActor.assumeIsolated { owner.changed(changes, reload: reload) }
        }
        guard let next = FSEventStreamCreate(nil, callback, &context, paths.map(\.path) as CFArray,
                                            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.4,
                                            FSEventStreamCreateFlags(flags)) else { return }
        stream = next
        FSEventStreamSetDispatchQueue(next, .main)
        if FSEventStreamStart(next) { watched = paths } else { stopStream() }
    }

    private func changed(_ changes: [String], reload: Bool) {
        if reload || changes.contains(where: { path in
            path == foldersFile.path || libraries.contains { $0.path == path }
        }) {
            reloadLibraries()
            return
        }
        let files = changes.lazy.filter { $0.hasSuffix(".acf") }
            .map { URL(fileURLWithPath: $0).standardizedFileURL }.filter { file in
            Self.isManifest(file) && self.libraries.contains { $0.path == file.deletingLastPathComponent().path }
        }
        if !files.isEmpty { refresh(Set(files)) }
    }

    private nonisolated static func isManifest(_ url: URL) -> Bool {
        url.lastPathComponent.hasPrefix("appmanifest_") && url.pathExtension == "acf"
    }

    private func refresh(_ files: Set<URL>) {
        var finished: [String] = []
        for url in files.sorted(by: { $0.path < $1.path }) {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                if !FileManager.default.fileExists(atPath: url.path) { forget(url) }
                continue
            }
            guard let next = SteamManifest(source: text), next != manifests[url] else { continue }
            let old = manifests.updateValue(next, forKey: url)
            if next.inProgress {
                let now = ProcessInfo.processInfo.systemUptime
                rates[url, default: SteamDownloadRate()].record(next, at: now)
                updatedAt[url] = now
            } else {
                rates[url] = nil
                updatedAt[url] = nil
                if old?.inProgress == true, next.ready { finished.append(next.name) }
            }
        }
        publish()
        finished.forEach { onDone?($0) }
    }

    private func forget(_ url: URL) {
        manifests[url] = nil
        rates[url] = nil
        updatedAt[url] = nil
    }

    private func publish() {
        expiry?.cancel()
        let now = ProcessInfo.processInfo.systemUptime
        var nextExpiry: TimeInterval?
        let rows: [Item] = manifests.compactMap { url, manifest in
            guard manifest.inProgress else { return nil }
            let expires = (updatedAt[url] ?? 0) + 30
            let estimate = expires > now ? rates[url]?.estimate() : nil
            if estimate?.speed != nil || estimate?.remaining != nil { nextExpiry = min(nextExpiry ?? expires, expires) }
            return Item(id: url.path, name: manifest.name, fraction: manifest.fraction, paused: manifest.paused,
                        speed: estimate?.speed, remaining: estimate?.remaining)
        }.sorted { ($0.paused ? 1 : 0, $0.name, $0.id) < ($1.paused ? 1 : 0, $1.name, $1.id) }
        if rows != items { items = rows }
        // Veri akışı kesilirse tek seferlik zamanlayıcı eski tahmini kaldırır.
        if let nextExpiry {
            expiry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0, nextExpiry - now)))
                if !Task.isCancelled { self?.publish() }
            }
        }
    }

    deinit {
        expiry?.cancel()
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}
