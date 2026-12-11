import AppKit
import SwiftUI

/// Disk bakımı: büyük dosyalar, eski indirilenler, önbellekler. Hiçbir şeyi kalıcı silmez; seçilenler Çöp'e taşınır.
@MainActor
final class Cleaner: ObservableObject {
    enum Kind: String, CaseIterable {
        case large = "Büyük dosyalar"
        case downloads = "Eski indirilenler"
        case caches = "Önbellekler"

        var icon: String {
            switch self {
            case .large: return "doc.zipper"
            case .downloads: return "arrow.down.circle"
            case .caches: return "internaldrive"
            }
        }
        var note: String {
            switch self {
            case .large: return L("500 MB'tan büyük, son 3 ayda açılmamış")
            case .downloads: return L("İndirilenler'de 30 günden eski")
            case .caches: return L("Uygulamalar gerekirse yeniden oluşturur")
            }
        }
    }

    struct Found: Identifiable, Equatable {
        let id = UUID()
        let url: URL
        let size: Int64
        let kind: Kind
        let date: Date?
    }

    nonisolated private let home = FileManager.default.homeDirectoryForCurrentUser
    @Published private(set) var scanning = false
    @Published private(set) var status = ""
    @Published private(set) var results: [Found] = []
    @Published var selected: Set<UUID> = []
    @Published private(set) var freed: Int64 = 0
    @Published private(set) var scannedOnce = false

    func scan() {
        guard !scanning else { return }
        scanning = true
        status = L("Taranıyor…")
        results = []
        selected = []
        Task.detached(priority: .utility) {
            let found = Cleaner.collect(home: self.home) { msg in
                Task { @MainActor in self.status = msg }
            }
            await MainActor.run {
                self.results = found
                // Önbellek ve eski indirilenler varsayılan seçili; büyük dosyalar elle seçilir.
                self.selected = Set(found.filter { $0.kind != .large }.map(\.id))
                self.scanning = false
                self.scannedOnce = true
                self.status = ""
            }
        }
    }

    func total(_ kind: Kind? = nil) -> Int64 {
        results.filter { kind == nil || $0.kind == kind }.reduce(0) { $0 + $1.size }
    }

    var selectedSize: Int64 {
        results.filter { selected.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    /// Seçilenleri Çöp'e taşır (geri alınabilir).
    func trashSelected() {
        var done: Int64 = 0
        var gone: Set<UUID> = []
        for f in results where selected.contains(f.id) {
            if (try? FileManager.default.trashItem(at: f.url, resultingItemURL: nil)) != nil {
                done += f.size
                gone.insert(f.id)
            }
        }
        results.removeAll { gone.contains($0.id) }
        selected.subtract(gone)
        freed += done
    }

    func reveal(_ f: Found) { NSWorkspace.shared.activateFileViewerSelecting([f.url]) }

    // MARK: Tarama (arka planda)

    nonisolated private static func collect(home: URL, progress: @escaping (String) -> Void) -> [Found] {
        let fm = FileManager.default
        var out: [Found] = []
        let now = Date()

        // 1) Eski indirilenler
        let downloads = home.appendingPathComponent("Downloads")
        if let items = try? fm.contentsOfDirectory(at: downloads, includingPropertiesForKeys: [.contentModificationDateKey, .addedToDirectoryDateKey], options: [.skipsHiddenFiles]) {
            for u in items {
                let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .contentModificationDateKey])
                let d = v?.addedToDirectoryDate ?? v?.contentModificationDate
                guard let d, now.timeIntervalSince(d) > 30 * 86400 else { continue }
                let size = allocatedSize(u)
                if size > 1_000_000 { out.append(Found(url: u, size: size, kind: .downloads, date: d)) }
            }
        }
        progress(L("Önbellekler…"))

        // 2) Önbellekler (~/Library/Caches, uygulama başına)
        let caches = home.appendingPathComponent("Library/Caches")
        if let items = try? fm.contentsOfDirectory(at: caches, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for u in items {
                // Apple'ın sistem önbelleklerine dokunma.
                if u.lastPathComponent.hasPrefix("com.apple.") { continue }
                let size = allocatedSize(u)
                if size > 50_000_000 { out.append(Found(url: u, size: size, kind: .caches, date: nil)) }
            }
        }
        progress(L("Büyük dosyalar…"))

        // 3) Büyük ve uzun süredir açılmamış dosyalar
        let skip: Set<String> = ["Library", "node_modules", ".Trash", "Applications", ".git"]
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .contentAccessDateKey, .isDirectoryKey]
        if let en = fm.enumerator(at: home, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            var seen = 0
            for case let u as URL in en {
                seen += 1
                if seen > 400_000 { break }
                if skip.contains(u.lastPathComponent) { en.skipDescendants(); continue }
                guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
                let size = Int64(v.totalFileAllocatedSize ?? 0)
                guard size > 500_000_000 else { continue }
                if let a = v.contentAccessDate, now.timeIntervalSince(a) < 90 * 86400 { continue }
                if out.contains(where: { $0.url == u }) { continue }
                out.append(Found(url: u, size: size, kind: .large, date: v.contentAccessDate))
            }
        }
        return out.sorted { $0.size > $1.size }
    }

    nonisolated private static func allocatedSize(_ u: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isDirectoryKey]
        guard let v = try? u.resourceValues(forKeys: keys) else { return 0 }
        if v.isDirectory != true { return Int64(v.totalFileAllocatedSize ?? 0) }
        var total: Int64 = 0
        if let en = FileManager.default.enumerator(at: u, includingPropertiesForKeys: Array(keys), options: []) {
            for case let f as URL in en {
                total += Int64((try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
            }
        }
        return total
    }
}

func byteText(_ b: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowedUnits = [.useMB, .useGB]
    return f.string(fromByteCount: b)
}

