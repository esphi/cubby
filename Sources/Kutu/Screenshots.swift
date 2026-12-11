import AppKit
import SwiftUI

/// Son ekran görüntüleri (Tendedero fikri, MIT © Alejandro Buján): masaüstünde kaybolmasın,
/// notch'tan kopyala, sürükle, at. Kullanıcı bir kez açar.
@MainActor
final class Screenshots: ObservableObject {
    struct Shot: Identifiable, Equatable {
        var id: URL { url }
        let url: URL
        let date: Date
    }

    @Published private(set) var shots: [Shot] = []
    @Published private(set) var folder: URL?
    /// Yeni bir görüntü geldi (kapalı notch'ta kısa haber için).
    var onNew: ((Shot) -> Void)?

    private var source: DispatchSourceFileSystemObject?
    private var fd: Int32 = -1
    private let key = "ekranIzle"
    private var known: Set<URL> = []

    init() {
        let d = UserDefaults.standard
        // Eski sürümde klasör ya da ana klasör izni verdiyse açık kalsın.
        if d.bool(forKey: key) || d.data(forKey: "ekranKlasoru") != nil || d.data(forKey: "evErisimi") != nil { enable() }
    }

    /// Klasörü macOS ayarından bulur. Masaüstü/Belgeler izni penceresi ilk açışta çıkar, o yüzden kullanıcı başlatır.
    func enable() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        UserDefaults.standard.set(true, forKey: key)
        folder = Self.captureFolder(home: home) ?? home.appendingPathComponent("Desktop", isDirectory: true)
        watch()
    }

    /// macOS ekran görüntüsü ayarındaki klasör (⇧⌘5 → Seçenekler → Kaydetme yeri).
    nonisolated static func captureFolder(home: URL) -> URL? {
        let plist = home.appendingPathComponent("Library/Preferences/com.apple.screencapture.plist")
        guard let d = NSDictionary(contentsOf: plist), var loc = d["location"] as? String, !loc.isEmpty else { return nil }
        if loc.hasPrefix("~") { loc = home.path + loc.dropFirst() }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: loc, isDirectory: &isDir), isDir.boolValue else { return nil }
        return URL(fileURLWithPath: loc, isDirectory: true)
    }

    private func watch() {
        source?.cancel()
        if fd >= 0 { close(fd) }
        guard let folder else { return }
        scan(initial: true)
        fd = Darwin.open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        s.setEventHandler { [weak self] in
            // Ekran görüntüsü dosyası yazılırken birkaç olay gelir; kısa gecikmeyle tek tarama.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                MainActor.assumeIsolated { self?.scan(initial: false) }
            }
        }
        s.resume()
        source = s
    }

    private func scan(initial: Bool) {
        guard let folder else { return }
        let keys: [URLResourceKey] = [.creationDateKey, .isRegularFileKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        var list: [Shot] = []
        for u in items where Self.isScreenshot(u) {
            let d = (try? u.resourceValues(forKeys: Set(keys)))?.creationDate ?? .distantPast
            list.append(Shot(url: u, date: d))
        }
        list.sort { $0.date > $1.date }
        let top = Array(list.prefix(24))
        if !initial, let newest = top.first, !known.contains(newest.url), Date().timeIntervalSince(newest.date) < 30 {
            onNew?(newest)
        }
        known = Set(top.map(\.url))
        if top != shots { shots = top }
    }

    /// macOS ekran görüntülerine özel etiket koyar; yoksa ada bak.
    nonisolated static func isScreenshot(_ u: URL) -> Bool {
        let ext = u.pathExtension.lowercased()
        guard ["png", "jpg", "jpeg", "heic", "tiff", "mov", "mp4"].contains(ext) else { return false }
        if getxattr(u.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0 { return true }
        let n = u.lastPathComponent.lowercased()
        return n.hasPrefix("ekran resmi") || n.hasPrefix("ekran görüntüsü") || n.hasPrefix("ekran kaydı")
            || n.hasPrefix("screenshot") || n.hasPrefix("screen shot") || n.hasPrefix("screen recording")
    }

}
