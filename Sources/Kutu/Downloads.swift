import Foundation

/// Süren indirmeler. Safari, Chrome ve Finder ilerlemeyi macOS'a kendileri bildirir; klasör taranmaz.
@MainActor
final class Downloads: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id: UUID
        var name: String
        var fraction: Double
    }

    @Published private(set) var items: [Item] = []
    var onDone: ((String) -> Void)?
    let steam = SteamDownloads()

    private var subscriber: Any?
    private var watches: [UUID: NSKeyValueObservation] = [:]

    func setEnabled(_ on: Bool) {
        guard on != (subscriber != nil) else { return }
        guard on else {
            if let s = subscriber { Progress.removeSubscriber(s) }
            subscriber = nil
            watches.removeAll()
            items.removeAll()
            return
        }
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        subscriber = Progress.addSubscriber(forFileURL: dir) { [weak self] p in
            let id = UUID()
            nonisolated(unsafe) let progress = p
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.begin(id, progress) } }
            return {
                let ok = progress.fractionCompleted >= 0.999 && !progress.isCancelled
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.end(id, finished: ok) } }
            }
        }
    }

    private func begin(_ id: UUID, _ p: Progress) {
        guard subscriber != nil else { return }
        items.append(Item(id: id, name: Self.cleanName(p.userInfo[.fileURLKey] as? URL ?? p.fileURL), fraction: p.fractionCompleted))
        watches[id] = p.observe(\.fractionCompleted) { [weak self] p, _ in
            let f = p.fractionCompleted, name = Self.cleanName(p.userInfo[.fileURLKey] as? URL ?? p.fileURL)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.update(id, f, name) } }
        }
    }

    private func update(_ id: UUID, _ f: Double, _ name: String) {
        // Yüzde değişmedikçe yeniden çizme.
        guard let i = items.firstIndex(where: { $0.id == id }), Int(items[i].fraction * 100) != Int(f * 100) else { return }
        items[i].fraction = f
        if !name.isEmpty { items[i].name = name }
    }

    private func end(_ id: UUID, finished: Bool) {
        watches[id] = nil
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: i)
        if finished { onDone?(item.name) }
    }

    /// Tarayıcıların geçici uzantısını at: "film.mp4.crdownload" → "film.mp4".
    nonisolated static func cleanName(_ url: URL?) -> String {
        guard let url else { return "" }
        return ["crdownload", "download", "part", "opdownload"].contains(url.pathExtension.lowercased())
            ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
    }
}
