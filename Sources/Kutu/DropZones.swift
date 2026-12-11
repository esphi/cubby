import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension FileAction {
    /// Sürüklerken hedef olarak çıkan en sık işler (en fazla 4).
    static func quick(for urls: [URL]) -> [FileAction] {
        guard !urls.isEmpty else { return [] }
        let kinds = Set(urls.map(kind))
        if kinds == [.image] { return [.toJPG, .shrink, .removeBackground, .imagesToPDF] }
        if kinds == [.pdf] { return urls.count > 1 ? [.mergePDF, .copyText] : [.copyText] }
        if kinds == [.video] { return [.compressVideo, .videoFrame] }
        return []
    }

    /// Sürüklenen dosyaların yolları (bırakmadan önce, yalnız türü anlamak için).
    static func draggedURLs() -> [URL] {
        let pb = NSPasteboard(name: .drag)
        return (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
}

/// Bırakma alanının yerleşimi: solda "Rafa koy", sağda işlem hedefleri.
/// Çizim ve isabet aynı hesabı kullanır; bıraktığın yer gördüğün yerdir.
struct DropLayout {
    let size: CGSize
    let count: Int
    static let gap: CGFloat = 8

    var shelf: CGRect {
        count == 0 ? CGRect(origin: .zero, size: size)
            : CGRect(x: 0, y: 0, width: (size.width * 0.36).rounded(), height: size.height)
    }

    func cell(_ i: Int) -> CGRect {
        let x0 = shelf.width + Self.gap
        let w = size.width - x0
        let cols = count >= 2 ? 2 : 1
        let rows = Int((Double(count) / Double(cols)).rounded(.up))
        let cw = (w - Self.gap * CGFloat(cols - 1)) / CGFloat(cols)
        let ch = (size.height - Self.gap * CGFloat(rows - 1)) / CGFloat(rows)
        return CGRect(x: x0 + CGFloat(i % cols) * (cw + Self.gap), y: CGFloat(i / cols) * (ch + Self.gap), width: cw, height: ch)
    }

    /// -1: raf, 0...: işlem, nil: boşluk.
    func zone(at p: CGPoint) -> Int? {
        if shelf.contains(p) { return -1 }
        for i in 0..<count where cell(i).insetBy(dx: -Self.gap / 2, dy: -Self.gap / 2).contains(p) { return i }
        return nil
    }
}

struct DropZonesView: View {
    let actions: [FileAction]
    /// -1: raf, 0...: işlem.
    let hovered: Int?
    var fileCount = 0

    var body: some View {
        GeometryReader { geo in
            let l = DropLayout(size: geo.size, count: actions.count)
            ZStack(alignment: .topLeading) {
                // Alttaki içerik bölgelerin arasından görünmesin.
                RoundedRectangle(cornerRadius: 14).fill(Color.black)
                    .frame(width: geo.size.width, height: geo.size.height)
                zone(icon: "tray.and.arrow.down.fill", title: L("Rafa koy"),
                     detail: fileCount > 0 ? L("%ld dosya", fileCount) : L("Sonra istediğin yere sürükle"),
                     color: Color(hex: "#7CC4FF"), on: hovered == -1, big: true)
                    .frame(width: l.shelf.width, height: l.shelf.height)
                    .offset(x: l.shelf.minX, y: l.shelf.minY)
                ForEach(Array(actions.enumerated()), id: \.element) { i, a in
                    let r = l.cell(i)
                    zone(icon: a.icon, title: a.title, detail: L("Bırak, hemen yapılsın"),
                         color: Color(hex: "#7EE0A1"), on: hovered == i, big: false)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
        }
        .animation(.snappy(duration: 0.16), value: hovered)
    }

    private func zone(icon: String, title: String, detail: String, color: Color, on: Bool, big: Bool) -> some View {
        VStack(spacing: big ? 8 : 5) {
            Image(systemName: icon).font(.system(size: big ? 24 : 17, weight: .semibold))
            Text(title).font(.system(size: big ? 15 : 13, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(detail).font(.system(size: 10.5, weight: .medium)).opacity(0.6)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(on ? Color.black : color)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).fill(on ? color : color.opacity(0.06)))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(style: StrokeStyle(lineWidth: on ? 0 : 1.6, dash: [6, 5]))
                .foregroundStyle(color.opacity(0.8))
        )
        .scaleEffect(on ? 1.02 : 1)
    }
}

/// Paneldeki bırakma: hangi bölgenin üstündeysen o iş yapılır.
struct ZoneDropDelegate: DropDelegate {
    let size: CGSize
    @Binding var actions: [FileAction]
    @Binding var hovered: Int?
    @Binding var active: Bool
    @Binding var fileCount: Int
    let drop: (Int, [URL]) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.fileURL]) }

    func dropEntered(info: DropInfo) {
        let urls = FileAction.draggedURLs()
        actions = FileAction.quick(for: urls)
        fileCount = urls.count
        active = true
        hovered = DropLayout(size: size, count: actions.count).zone(at: info.location)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let z = DropLayout(size: size, count: actions.count).zone(at: info.location)
        if z != hovered { hovered = z }
        return DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) {
        active = false
        hovered = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let zone = DropLayout(size: size, count: actions.count).zone(at: info.location) ?? -1
        let providers = info.itemProviders(for: [.fileURL])
        active = false
        hovered = nil
        Shelf.loadURLs(from: providers) { urls in
            MainActor.assumeIsolated { if !urls.isEmpty { drop(zone, urls) } }
        }
        return true
    }
}
