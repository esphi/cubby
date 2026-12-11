import AppKit
import QuickLookThumbnailing
import SwiftUI

// MARK: - Dosyalar: solda dosyalar, sağda seçilenle ne yapılacağı

/// Raftaki dosyalar ve ekran görüntüleri aynı ekranda, aynı düğmelerle. Her zaman bir şey seçilidir;
/// sağdaki düğmelerin neye uygulanacağı büyük önizlemeden bellidir.
struct FilesTab: View {
    @ObservedObject var shelf: Shelf
    @ObservedObject var screenshots: Screenshots
    @AppStorage("rafGorunum") private var showShots = false
    @State private var picked: Set<URL> = []

    private var urls: [URL] { showShots ? screenshots.shots.map(\.url) : shelf.items.reversed().map(\.url) }
    /// Seçim yoksa en yenisi seçili sayılır.
    private var selection: [URL] {
        let s = urls.filter(picked.contains)
        return s.isEmpty ? Array(urls.prefix(1)) : s
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                header
                if showShots, screenshots.folder == nil {
                    EmptyNote(icon: "camera.viewfinder", title: L("Ekran görüntülerin burada dursun"),
                              text: L("Çektiğin her görüntü burada belirir; kopyala, dönüştür ya da sürükle."),
                              button: L("Ekran görüntülerimi göster")) { screenshots.enable() }
                } else if urls.isEmpty, showShots {
                    EmptyNote(icon: "camera.viewfinder", title: L("Henüz ekran görüntüsü yok"), text: L("⇧⌘4 ile bir tane al, burada belirir."))
                } else if urls.isEmpty {
                    DropInvite(add: addFiles)
                } else {
                    grid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if !selection.isEmpty {
                FileInspector(shelf: shelf, urls: selection, onShelf: !showShots) { picked = [] }
                    .frame(width: 372)
            }
        }
        // Sonuç hazır olunca raf açılır ve sonuç seçili gelir: "nereye gitti?" diye aranmaz.
        .onChange(of: shelf.results) { _, r in
            guard !r.isEmpty else { return }
            showShots = false
            picked = Set(r)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                segment(L("Raf"), shelf.items.count, on: !showShots) { showShots = false }
                segment(L("Ekran görüntüleri"), screenshots.shots.count, on: showShots) { showShots = true }
            }
            .padding(2)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            Spacer(minLength: 0)
            if urls.count > 1 {
                LabeledChip(icon: "checkmark.circle", title: selection.count == urls.count ? L("Seçimi bırak") : L("Tümünü seç")) {
                    picked = selection.count == urls.count ? [] : Set(urls)
                }
            }
            if !showShots, !urls.isEmpty { LabeledChip(icon: "plus", title: L("Dosya ekle"), action: addFiles) }
        }
        .frame(height: 28)
    }

    private func segment(_ t: String, _ n: Int, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button { run(); picked = [] } label: {
            HStack(spacing: 5) {
                Text(t)
                if n > 0 { Text("\(n)").monospacedDigit().opacity(0.6) }
            }
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(on ? 1 : 0.6))
            .padding(.horizontal, 11).frame(height: 24)
            .background(Capsule().fill(Color.white.opacity(on ? 0.16 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                ForEach(urls, id: \.self) { u in
                    FileTile(url: u, selected: selection.contains(u), fresh: shelf.results.contains(u))
                        .onDrag { NSItemProvider(object: u as NSURL) }
                        .onTapGesture(count: 2) { NSWorkspace.shared.open(u) }
                        .onTapGesture { tap(u) }
                        .accessibilityAddTraits(selection.contains(u) ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        .scrollIndicators(.never)
    }

    private func tap(_ u: URL) {
        let many = !NSEvent.modifierFlags.intersection([.command, .shift]).isEmpty
        guard many else { picked = [u]; return }
        var s = Set(selection)
        if s.contains(u), s.count > 1 { s.remove(u) } else { s.insert(u) }
        picked = s
    }

    private func addFiles() {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.prompt = L("Rafa koy")
        NSApp.activate(ignoringOtherApps: true)
        p.begin { r in
            MainActor.assumeIsolated { if r == .OK { shelf.add(p.urls) } }
        }
    }
}

private struct FileTile: View {
    let url: URL
    let selected: Bool
    let fresh: Bool
    @State private var hover = false

    var body: some View {
        VStack(spacing: 5) {
            FileThumb(url: url, side: 220)
                .frame(height: 62)
                .frame(maxWidth: .infinity)
            Text(url.lastPathComponent)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(selected ? 1 : 0.75))
                .lineLimit(1).truncationMode(.middle)
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(selected ? 0.14 : (hover ? 0.09 : 0.05))))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color(hex: "#7CC4FF").opacity(selected ? 1 : 0), lineWidth: 1.5))
        .overlay(alignment: .topTrailing) {
            if fresh {
                Text(L("Yeni")).font(.system(size: 9.5, weight: .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color(hex: "#7EE0A1"))).padding(5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 11))
        .onHover { hover = $0 }
        .help(url.lastPathComponent + "\n" + L("Çift tıkla: aç · ⌘ ile birden çok seç · sürükle: taşı"))
    }
}

/// Seçilen dosya büyükçe, altında üç soruya göre ayrılmış işler: biçimi değiştir, düzenle, içindekini al.
private struct FileInspector: View {
    @ObservedObject var shelf: Shelf
    let urls: [URL]
    let onShelf: Bool
    let cleared: () -> Void
    @State private var copied = false

    var body: some View {
        let actions = FileAction.available(for: urls)
        Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 11) {
                    FileThumb(url: urls[0], side: 320)
                        .frame(width: 112, height: 76)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
                        .onDrag { NSItemProvider(object: urls[0] as NSURL) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(urls.count == 1 ? urls[0].lastPathComponent : L("%ld dosya seçili", urls.count))
                            .font(.system(size: 12.5, weight: .bold)).lineLimit(2).truncationMode(.middle)
                        Text(FileInfo.line(urls)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                status
                if actions.isEmpty {
                    Text(Set(urls.map(FileAction.kind)).count > 1 ? L("Farklı türler birlikte dönüştürülemez. Tek tür seç.") : L("Bu tür dönüştürülemiyor, ama rafta durur: istediğin yere sürükle."))
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(FileAction.Group.allCases, id: \.self) { g in
                        let list = actions.filter { $0.group == g && !$0.pointless(for: urls) }
                        if !list.isEmpty { row(g, list) }
                    }
                }
                .disabled(shelf.busy)
                .opacity(shelf.busy ? 0.4 : 1)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    LabeledChip(icon: copied ? "checkmark" : "doc.on.doc", title: copied ? L("Kopyalandı") : L("Kopyala"), active: copied, help: L("Dosyayı kopyalar; Finder'a ya da mesaja yapıştır"), action: copy)
                    LabeledChip(icon: "airplayaudio", title: "AirDrop") { shelf.airDrop(urls) }
                    LabeledChip(icon: "folder", title: "Finder") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                    Spacer(minLength: 0)
                    if onShelf {
                        LabeledChip(icon: "minus.circle", title: L("Kaldır"), help: L("Raftan kaldırır, dosya silinmez")) { shelf.remove(urls); cleared() }
                    } else {
                        LabeledChip(icon: "trash", title: L("Sil"), help: L("Çöp'e taşır")) { urls.forEach { try? FileManager.default.trashItem(at: $0, resultingItemURL: nil) }; cleared() }
                    }
                }
            }
        }
    }

    @ViewBuilder private var status: some View {
        if shelf.busy || shelf.status != nil {
            HStack(spacing: 7) {
                if shelf.busy { ProgressView().controlSize(.small) } else { Image(systemName: "info.circle.fill") }
                Text(shelf.status ?? "").lineLimit(2)
            }
            .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color(hex: "#7EE0A1"))
        }
    }

    private func row(_ g: FileAction.Group, _ list: [FileAction]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(g.title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55)).frame(width: 62, alignment: .leading)
            FlowLayout(spacing: 5) {
                ForEach(list) { a in
                    ActionChip(title: a.shortTitle, help: a.explanation) { shelf.perform(a, on: urls) }
                }
            }
        }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(urls as [NSURL])
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}

private struct ActionChip: View {
    let title: String
    let help: String
    let run: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: run) {
            Text(title).font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(hover ? Color.black : Color(hex: "#A9D8FF"))
                .padding(.horizontal, 10).frame(height: 25)
                .background(RoundedRectangle(cornerRadius: 8).fill(hover ? Color(hex: "#7CC4FF") : Color(hex: "#7CC4FF").opacity(0.16)))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
    }
}

/// Raf boşken: ne bırakılır, ne olur. Sürüklemeyi bilmeyen için düğme de var.
private struct DropInvite: View {
    let add: () -> Void

    var body: some View {
        HStack(spacing: 22) {
            VStack(spacing: 10) {
                Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(Color(hex: "#7CC4FF"))
                Text(L("Dosyayı buraya sürükle")).font(.system(size: 15, weight: .bold, design: .rounded))
                Text(L("Bir dosyayı çentiğe doğru sürükleyince panel kendiliğinden açılır.")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button(action: add) {
                    Text(L("Dosya seç")).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.black)
                        .padding(.horizontal, 16).padding(.vertical, 7).background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 13) {
                row("photo.fill", "#FFB86B", L("Fotoğraf"), L("JPG, PNG, HEIC ya da PDF yap, küçült, arka planını sil, yazısını al"))
                row("doc.richtext.fill", "#FF8A80", "PDF", L("Birkaçını birleştir, yazısını kopyala"))
                row("film.fill", "#B39DFF", L("Video"), L("Küçült, içinden kare al"))
                row("doc.fill", "#7CC4FF", L("Diğer dosyalar"), L("Burada beklesin, sonra istediğin yere sürükle"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 1.3, dash: [6, 5])).foregroundStyle(.white.opacity(0.2)))
    }

    private func row(_ icon: String, _ color: String, _ title: String, _ what: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: color)).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .bold))
                Text(what).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Boş ekran: ne olduğunu söyler, varsa ilk adımı verir.
struct EmptyNote: View {
    let icon: String
    let title: String
    let text: String
    var button: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 26, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
            Text(title).font(.system(size: 13.5, weight: .bold, design: .rounded))
            Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
                .frame(maxWidth: 340).fixedSize(horizontal: false, vertical: true)
            if let button {
                Button(action: action) {
                    Text(button).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.black)
                        .padding(.horizontal, 14).padding(.vertical, 7).background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Küçük resim ve dosya bilgisi

struct FileThumb: View {
    let url: URL
    let side: CGFloat
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let i = image ?? (MascotImages.staticRender ? Self.quick(url, side) : nil) {
                Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 5))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().aspectRatio(contentMode: .fit)
            }
        }
        .task(id: url) {
            image = nil
            let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: 2, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req).nsImage
        }
    }

    /// Önizleme aracı için eşzamanlı küçük resim.
    static func quick(_ url: URL, _ side: CGFloat) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side * 2] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: .zero)
    }
}

enum FileInfo {
    /// "PNG · 1284 × 820 · 412 KB"; çokluysa toplam boyut.
    static func line(_ urls: [URL]) -> String {
        let bytes = urls.compactMap { (try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }.reduce(0, +)
        guard urls.count == 1, let u = urls.first else { return L("toplam %@", byteText(Int64(bytes))) }
        var parts = [u.pathExtension.uppercased()]
        if FileAction.kind(u) == .image, let src = CGImageSourceCreateWithURL(u as CFURL, nil),
           let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int {
            parts.append("\(w) × \(h)")
        }
        parts.append(byteText(Int64(bytes)))
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension FileAction {
    enum Group: CaseIterable {
        case format, edit, take
        var title: String {
            switch self {
            case .format: L("Biçim")
            case .edit: L("Düzenle")
            case .take: L("İçinden al")
            }
        }
    }

    var group: Group {
        switch self {
        case .toJPG, .toPNG, .toHEIC, .imagesToPDF: .format
        case .shrink, .stripMetadata, .removeBackground, .mergePDF, .compressVideo: .edit
        case .copyText, .readQR, .videoFrame: .take
        }
    }

    /// Satır başlığı "Biçim" iken düğmede "JPG yap" demeye gerek yok.
    var shortTitle: String {
        switch self {
        case .toJPG: "JPG"
        case .toPNG: "PNG"
        case .toHEIC: "HEIC"
        case .imagesToPDF: "PDF"
        case .stripMetadata: L("Konumu sil")
        case .compressVideo: L("Küçült")
        default: title
        }
    }

    var explanation: String {
        switch self {
        case .toJPG: L("Her yerde açılır, en uyumlu biçim")
        case .toPNG: L("Kayıpsız; ekran görüntüsü ve saydam resim için")
        case .toHEIC: L("JPG'den küçük; Apple aygıtları için")
        case .imagesToPDF: L("Seçilen resimleri tek PDF yapar")
        case .shrink: L("Uzun kenarı 1600 piksele indirir; mesaj ve e-posta için")
        case .stripMetadata: L("Konum, kamera ve tarih bilgisini siler")
        case .removeBackground: L("Öndeki kişiyi ya da nesneyi ayırır, saydam PNG verir")
        case .copyText: L("İçindeki yazıyı okur, kopyalar")
        case .readQR: L("QR kodunu ya da barkodu okur, kopyalar")
        case .mergePDF: L("Seçilen PDF'leri tek dosyada birleştirir")
        case .compressVideo: L("720p'ye indirir; göndermesi kolaylaşır")
        case .videoFrame: L("Ortasındaki kareyi resim olarak kaydeder")
        }
    }

    /// JPG dosyada "JPG yap" göstermenin anlamı yok.
    func pointless(for urls: [URL]) -> Bool {
        let ext = Set(urls.map { $0.pathExtension.lowercased() })
        switch self {
        case .toJPG: return ext.isSubset(of: ["jpg", "jpeg"])
        case .toPNG: return ext == ["png"]
        case .toHEIC: return ext == ["heic"]
        default: return false
        }
    }
}
