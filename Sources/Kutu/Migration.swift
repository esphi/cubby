import Foundation

/// İlk sürümler sandbox içindeydi. Ses/parlaklık tuşları ve Claude/Codex takibi sandbox'ta çalışmadığı için
/// çıkıldı; eski ayar, not, metin ve pano bir kez kopyalanır. Eski klasör silinmez.
enum Migration {
    private static let done = "sandboxTasindi"

    /// Uygulamanın veri klasörü. Önizleme aracı gerçek verinin üstüne yazmasın diye ayrı klasör kullanır.
    static let dataDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(CommandLine.arguments.contains("--onizle") ? "Kutu-onizleme" : "Kutu", isDirectory: true)

    static func run() {
        let d = UserDefaults.standard, fm = FileManager.default
        guard let id = Bundle.main.bundleIdentifier, !d.bool(forKey: done) else { return }
        let home = fm.homeDirectoryForCurrentUser
        let old = home.appendingPathComponent("Library/Containers/\(id)/Data/Library")
        guard fm.fileExists(atPath: old.path) else { d.set(true, forKey: done); return }

        let plist = old.appendingPathComponent("Preferences/\(id).plist")
        let src = old.appendingPathComponent("Application Support/Kutu")
        let dst = home.appendingPathComponent("Library/Application Support/Kutu")
        do {
            if fm.fileExists(atPath: plist.path) {
                let raw = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil)
                for (k, v) in raw as? [String: Any] ?? [:] where d.object(forKey: k) == nil { d.set(v, forKey: k) }
            }
            if fm.fileExists(atPath: src.path) {
                if fm.fileExists(atPath: dst.path) {
                    try fm.moveItem(at: dst, to: dst.deletingLastPathComponent().appendingPathComponent("Kutu-\(Int(Date().timeIntervalSince1970))"))
                }
                try fm.copyItem(at: src, to: dst)
            }
            d.set(true, forKey: done)
        } catch {
            // İşaretlenmez: sonraki açılışta yeniden denenir.
            NSLog("Cubby: eski veriler taşınamadı: \(error)")
        }
    }
}
