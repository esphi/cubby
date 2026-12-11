import AppKit
import SwiftUI

// MARK: - Pano: kopyaladıkların. Solda liste, sağda seçilenin tamamı ve yapılabilecekler.

struct ClipboardTab: View {
    @ObservedObject var clipboard: ClipboardHistory
    var agenda: Agenda
    @ObservedObject var store: Store
    @ObservedObject var controller: NotchController
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var selected: UUID?
    @State private var note: String?
    @State private var confirmClear = false

    enum Filter: CaseIterable {
        case all, text, link, image, pinned
        var title: String {
            switch self {
            case .all: L("Hepsi")
            case .text: L("Yazı")
            case .link: L("Bağlantı")
            case .image: L("Resim")
            case .pinned: L("Sabit")
            }
        }
        func keeps(_ e: ClipboardHistory.Entry) -> Bool {
            switch self {
            case .all: true
            case .text: !e.isImage && ClipAction.url(in: e.text) == nil
            case .link: !e.isImage && ClipAction.url(in: e.text) != nil
            case .image: e.isImage
            case .pinned: e.pinned
            }
        }
    }

    private var list: [ClipboardHistory.Entry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return clipboard.entries.filter { filter.keeps($0) && (q.isEmpty || $0.text.localizedCaseInsensitiveContains(q)) }
    }

    private var current: ClipboardHistory.Entry? { list.first { $0.id == selected } ?? list.first }

    var body: some View {
        Group {
            if !store.settings.panoGecmisi {
                EmptyNote(icon: "doc.on.clipboard", title: L("Pano geçmişi kapalı"), text: L("Açarsan kopyaladığın yazı, bağlantı ve resimler burada birikir. Şifreler kaydedilmez."),
                          button: L("Aç")) { store.settings.panoGecmisi = true }
            } else if clipboard.entries.isEmpty && !controller.clipboardKeyboardOpen {
                EmptyNote(icon: "doc.on.clipboard", title: L("Kopyaladıkların burada birikir"), text: L("Herhangi bir yerde ⌘C yap, sonra buraya dön. Eski bir kopyaya tıklayınca yeniden kopyalanır. ⌃⌥V burayı her yerden açar."))
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        search
                        entries
                    }
                    .frame(width: 430)
                    if let e = current { detail(e) }
                }
            }
        }
        .task(id: controller.clipboardKeyboardOpen) {
            guard controller.clipboardKeyboardOpen else { return }
            await Task.yield()
            searchFocused = !Task.isCancelled
        }
        .onReceive(controller.clipboardKeyboard.commands, perform: handle)
    }

    private func handle(_ command: ClipboardKeyboard.Command) {
        guard store.settings.panoGecmisi else { return }
        let rows = list
        switch command {
        case .move(let delta):
            guard !rows.isEmpty else { return }
            let index = rows.firstIndex { $0.id == current?.id } ?? 0
            selected = rows[max(0, min(rows.count - 1, index + delta))].id
        case .paste(let index, let plain):
            let entry = index.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
            guard let entry = index == nil ? current : entry,
                  clipboard.copy(entry, plain: plain) else { return }
            controller.closeClipboard(changeCount: NSPasteboard.general.changeCount)
        }
    }

    private var search: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                TextField(L("Kopyaladıklarında ara"), text: $query).focused($searchFocused).onChange(of: query) { _, _ in selected = nil }.textFieldStyle(.plain).font(.system(size: 12))
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            HStack(spacing: 1) {
                ForEach(Filter.allCases, id: \.self) { f in
                    Button { filter = f; selected = nil } label: {
                        Text(f.title).font(.system(size: 11, weight: .semibold, design: .rounded)).fixedSize()
                            .foregroundStyle(.white.opacity(filter == f ? 1 : 0.6))
                            .padding(.horizontal, 8).frame(height: 24)
                            .background(Capsule().fill(Color.white.opacity(filter == f ? 0.16 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2).background(Capsule().fill(Color.white.opacity(0.07)))
        }
    }

    private var entries: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if list.isEmpty {
                        Text(L("Bulunamadı.")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity).padding(.top, 40)
                    }
                    ForEach(list) { e in
                        ClipRow(entry: e, image: clipboard.imageURL(e), preview: clipboard.imagePreview(e), selected: e.id == current?.id, meta: meta(e)) {
                            selected = e.id
                            clipboard.copy(e)
                            say(L("Kopyalandı, ⌘V ile yapıştır"))
                        }
                        .id(e.id)
                    }
                }
            }
            .scrollIndicators(.never)
            .onChange(of: selected) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func detail(_ e: ClipboardHistory.Entry) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text(note ?? meta(e)).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                        .foregroundStyle(note == nil ? .white.opacity(0.6) : Color(hex: "#7EE0A1"))
                    Spacer()
                    if confirmClear {
                        Text(L("Sabitler kalır")).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
                        LabeledChip(icon: "trash", title: L("Hepsini sil"), active: true) { clipboard.clear(); confirmClear = false }
                        LabeledChip(icon: "xmark", title: L("Vazgeç")) { confirmClear = false }
                    } else {
                        LabeledChip(icon: "trash", title: L("Geçmişi temizle")) { confirmClear = true }
                    }
                }
                ScrollView {
                    if let preview = clipboard.imagePreview(e) {
                        Image(decorative: preview, scale: 1).resizable().scaledToFit()
                            .frame(maxWidth: .infinity).frame(maxHeight: 190)
                    } else if let u = clipboard.imageURL(e) {
                        FileThumb(url: u, side: 700).frame(maxWidth: .infinity).frame(maxHeight: 190)
                    } else {
                        Text(e.text).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.92)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .scrollIndicators(.never)
                FlowLayout(spacing: 6) {
                    LabeledChip(icon: "doc.on.doc", title: L("Kopyala")) { clipboard.copy(e); say(L("Kopyalandı, ⌘V ile yapıştır")) }
                    ForEach(ClipAction.available(for: e)) { a in LabeledChip(icon: a.icon, title: a.title) { run(a, e) } }
                    LabeledChip(icon: e.pinned ? "pin.slash" : "pin", title: e.pinned ? L("Sabitlemeyi kaldır") : L("Sabitle"), help: L("Sabitlenen en üstte durur, silinmez")) { clipboard.togglePin(e) }
                    LabeledChip(icon: "xmark", title: L("Sil")) { clipboard.remove(e); selected = nil }
                }
            }
        }
    }

    private func run(_ a: ClipAction, _ e: ClipboardHistory.Entry) {
        switch a {
        case .openLink:
            if let u = ClipAction.url(in: e.text) { NSWorkspace.shared.open(u) }
        case .prettyJSON:
            if let p = ClipAction.prettyJSON(e.text) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(p, forType: .string)
                say(L("Biçimli JSON panoda"))
            }
        case .makeQR:
            if let img = ClipAction.qrImage(e.text) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.writeObjects([img])
                say(L("QR görseli panoda"))
            }
        case .remind:
            if !agenda.remindersAllowed { agenda.connectReminders() } else if agenda.addTodo(String(e.text.prefix(240))) { say(L("Anımsatıcılara eklendi")) }
        case .toNote:
            let n = store.note
            store.note = n + (n.isEmpty || n.hasSuffix("\n") ? "" : "\n") + e.text
            say(L("Nota eklendi"))
        }
    }

    private func say(_ t: String) {
        note = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { if note == t { note = nil } }
    }

    private func meta(_ e: ClipboardHistory.Entry) -> String {
        let now = Date()
        var ago = L("az önce")
        if now.timeIntervalSince(e.date) >= 10 {
            let f = RelativeDateTimeFormatter()
            f.locale = trLocale
            f.unitsStyle = .short
            ago = f.localizedString(for: min(e.date, now), relativeTo: now)
        }
        return [e.app, ago].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct ClipRow: View {
    let entry: ClipboardHistory.Entry
    let image: URL?
    let preview: CGImage?
    let selected: Bool
    let meta: String
    let copy: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: copy) {
            HStack(spacing: 10) {
                Group {
                    if let preview {
                        Image(decorative: preview, scale: 1).resizable().scaledToFit()
                    } else if let image { FileThumb(url: image, side: 90) } else {
                        Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                    }
                }
                .frame(width: 34, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.isImage ? L("Resim") + (entry.text.isEmpty ? "" : " · " + line) : line)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
                    Text(meta).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
                Spacer(minLength: 4)
                if hover { Text(L("Kopyala")).font(.system(size: 10.5, weight: .bold)).foregroundStyle(Color(hex: "#7CC4FF")) }
                else if entry.pinned { Image(systemName: "pin.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(hex: "#FFB86B")) }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(selected ? 0.13 : (hover ? 0.08 : 0.04))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }

    private var line: String { entry.text.split(whereSeparator: \.isWhitespace).prefix(40).joined(separator: " ") }
    private var icon: String { ClipAction.url(in: entry.text) != nil ? "link" : "text.alignleft" }
}
