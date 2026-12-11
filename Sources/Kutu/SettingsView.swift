import ServiceManagement
import SwiftUI

/// Ayarlar: macOS Sistem Ayarları gibi solda simgeli bölümler, sağda içerik.
struct SettingsView: View {
    @ObservedObject var store: Store

    enum Pane: String, CaseIterable, Identifiable {
        case genel, notch, gorunum, prompter, raf, hava, ajanda, kisayol, hakkinda
        var id: String { rawValue }

        var title: String {
            switch self {
            case .genel: return L("Genel")
            case .notch: return L("Çentik ve sekmeler")
            case .gorunum: return L("Görünüm")
            case .prompter: return L("Metin oku")
            case .raf: return L("Dosyalar ve pano")
            case .hava: return L("Hava ve maç")
            case .ajanda: return L("Ajanda")
            case .kisayol: return L("Kısayollar")
            case .hakkinda: return L("Hakkında")
            }
        }

        var icon: String {
            switch self {
            case .genel: return "gearshape.fill"
            case .notch: return "rectangle.topthird.inset.filled"
            case .gorunum: return "paintpalette.fill"
            case .prompter: return "text.alignleft"
            case .raf: return "tray.full.fill"
            case .hava: return "cloud.sun.fill"
            case .ajanda: return "calendar"
            case .kisayol: return "keyboard.fill"
            case .hakkinda: return "info.circle.fill"
            }
        }
    }

    @State private var pane: Pane

    init(store: Store, pane: Pane = CommandLine.arguments.compactMap(Pane.init).first ?? .genel) {
        self.store = store
        _pane = State(initialValue: pane)
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 2) {
                ForEach(Pane.allCases) { p in
                    Button { pane = p } label: {
                        HStack(spacing: 9) {
                            Image(systemName: p.icon).font(.system(size: 11, weight: .semibold)).frame(width: 18)
                                .foregroundStyle(pane == p ? Color(hex: "#7CC4FF") : .white.opacity(0.6))
                            Text(p.title).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1)
                                .foregroundStyle(.white.opacity(pane == p ? 1 : 0.75))
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(pane == p ? 0.13 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 176)
            Group {
                switch pane {
                case .genel: GeneralPane(store: store)
                case .notch: NotchPane(store: store)
                case .gorunum: AppearancePane(settings: $store.settings)
                case .prompter: PrompterPane(store: store)
                case .raf: ShelfPane(store: store)
                case .hava: WeatherPane(store: store)
                case .ajanda:
                    if let agenda = AppDelegate.shared?.controller.agenda { CaptureSettings(store: store, agenda: agenda) }
                case .kisayol:
                    if let snap = AppDelegate.shared?.controller.windowSnap { ShortcutsPane(snap: snap) }
                case .hakkinda: AboutPane()
                }
            }
            .toggleStyle(CubbySwitch())
            .buttonStyle(CubbyButton())
            .textFieldStyle(CubbyField())
            .id(pane)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }
}

// MARK: - Ortak yardımcılar

@MainActor
private func binding<T>(_ store: Store, _ kp: WritableKeyPath<Settings, T>) -> Binding<T> {
    Binding(get: { store.settings[keyPath: kp] }, set: { store.settings[keyPath: kp] = $0 })
}

@MainActor
private func colorBinding(_ store: Store, _ kp: WritableKeyPath<Settings, String>) -> Binding<Color> {
    Binding(get: { Color(hex: store.settings[keyPath: kp]) }, set: { store.settings[keyPath: kp] = $0.hex })
}

private struct Hint: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Bölümler

private struct GeneralPane: View {
    @ObservedObject var store: Store
    @State private var loginItem = SMAppService.mainApp.status == .enabled

    var body: some View {
        SettingsPage {
            SettingsSection {
                Segments(title: L("Dil"), options: [("sistem", L("Sistem dili")), ("tr", "Türkçe"), ("en", "English")], selection: binding(store, \.arayuzDili))
            }
            SettingsSection {
                Segments(title: L("Panel açılsın"), options: [("uzerine", L("Üzerine gelince")), ("tik", L("Tıklayınca"))], selection: binding(store, \.acilma))
                Toggle(L("Mac açılınca başlat"), isOn: $loginItem)
                    .onChange(of: loginItem) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            loginItem = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
            SettingsSection {
                Button(L("Tanıtımı yeniden göster")) { AppDelegate.shared?.showIntro() }
            }
        }
    }
}

private struct RhythmHint: View {
    @ObservedObject var rhythm: MusicRhythm

    var body: some View {
        Hint(text: rhythm.status == .unavailable
             ? L("Ritim için ses sinyali alınamadı. Sistem sesi iznini kontrol et. Tam çizgi gösterilir.")
             : L("Ritim sistem sesi izni ister. Ses ölçülemezse tam çizgi gösterilir."))
    }
}

private struct NotchPane: View {
    @ObservedObject var store: Store
    @State private var snapTrusted = false

    var body: some View {
        SettingsPage {
            SettingsSection(L("Kapalı çentikte göster")) {
                Toggle(L("Hava (boştayken solda)"), isOn: binding(store, \.kapaliHava))
                Toggle(L("Çalan şarkı (kapak + Cubby)"), isOn: binding(store, \.kapaliMuzik))
                Dropdown(title: L("Müzik çizgisi"), options: [
                    (.ilerleme, L("Şarkı ilerlemesi")), (.dolu, L("Tam çizgi")),
                    (.ritim, L("Müziğin ritmi")), (.kapali, L("Çizgiyi kapat")),
                ], selection: binding(store, \.muzikCizgisi))
                if store.settings.muzikCizgisi == .ritim {
                    if #available(macOS 14.2, *), let rhythm = AppDelegate.shared?.controller?.musicRhythm {
                        RhythmHint(rhythm: rhythm)
                    } else {
                        Hint(text: L("Ritim için macOS 14.2 veya sonrası gerekir. Tam çizgi gösterilir."))
                    }
                }
                Toggle(L("Şarkı sözü şeridi"), isOn: binding(store, \.sozSeridi))
                if #available(macOS 14.2, *) {
                    Toggle(L("Görüşmede müziği duraklat"), isOn: binding(store, \.gorusmedeDuraklat))
                }
                Toggle(L("Şarkı değişince adını kısa göster"), isOn: binding(store, \.sarkiAdiGoster))
                Toggle(L("Yaklaşan toplantı"), isOn: binding(store, \.kapaliToplanti))
                Toggle(L("Odak süresi"), isOn: binding(store, \.kapaliOdak))
                Toggle(L("Şarj ve düşük pil"), isOn: binding(store, \.kapaliPil))
                Toggle(L("İnternet kopunca"), isOn: binding(store, \.kapaliInternet))
                Toggle(L("Canlı maç"), isOn: binding(store, \.kapaliMac))
                Toggle(L("Claude ve Codex: çalışıyor, bitti"), isOn: binding(store, \.kapaliAjan))
                Toggle(L("İndirme ilerlemesi"), isOn: binding(store, \.kapaliIndirme))
                Toggle(L("Steam indirmeleri"), isOn: binding(store, \.steamIndirme))
                Toggle(L("Radyo"), isOn: binding(store, \.radyo))
                Toggle(L("Kamera ve mikrofon uyarıları"), isOn: binding(store, \.kapaliGizlilik))
            }
            SettingsSection(L("Yapay zekâ")) {
                if let cards = AppDelegate.shared?.controller?.claudePermissions {
                    ClaudePermissionToggle(cards: cards, store: store)
                }
            }
            SettingsSection(L("Sekmeler")) {
                ForEach(PanelTab.allCases.filter { $0 != .ana && ($0 != .kullanim || AgentWatch.installed) }, id: \.self) { t in
                    Toggle(isOn: Binding(
                        get: { PanelTab.visible(store.settings).contains(t) },
                        set: { on in
                            if t == .piyasa {
                                store.settings.piyasaSekmesi = on
                            } else {
                                store.settings.gizliSekmeler.removeAll { $0 == t.rawValue }
                                if !on { store.settings.gizliSekmeler.append(t.rawValue) }
                            }
                            if !on, let c = AppDelegate.shared?.controller, c.tab == t { c.tab = .ana }
                        }
                    )) {
                        Text(t.title)
                        Hint(text: t.hint)
                    }
                }
            }
            SettingsSection(L("Pencere hizalama")) {
                Toggle(L("Çentiğe sürükleyerek hizala"), isOn: binding(store, \.pencereHizala))
                    .onChange(of: store.settings.pencereHizala) { _, enabled in
                        if enabled { snapTrusted = AXIsProcessTrusted() }
                    }
                if store.settings.pencereHizala, !snapTrusted {
                    AccessibilityPermission(text: L("Pencereleri taşımak ve boyutlandırmak için Erişilebilirlik izni gerekiyor."))
                }
            }
            SettingsSection(L("Ses ve parlaklık")) {
                Toggle(L("Ses ve parlaklığı çentikte göster"), isOn: binding(store, \.sesParlaklik))
                    .onChange(of: store.settings.sesParlaklik) { _, on in if on, !AXIsProcessTrusted() { Levels.askPermission() } }
                if store.settings.sesParlaklik, let l = AppDelegate.shared?.controller.levels { LevelsPermission(levels: l) }
            }
            SettingsSection(L("Göz molası")) {
                Toggle(L("20 dakikada bir 20 saniye uzağa baktır"), isOn: binding(store, \.gozMolasi))
                Hint(text: L("Kamera açıkken ve metin akarken rahatsız etmez. Mac'in başından kalkınca süre sıfırlanır."))
            }
        }
        .onAppear { if store.settings.pencereHizala { snapTrusted = AXIsProcessTrusted() } }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
            if store.settings.pencereHizala { snapTrusted = AXIsProcessTrusted() }
        }
    }
}

private let cubbyGridColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 10)

private struct CubbyTile: View {
    let thumbnail: CubbyThumbnail
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .frame(maxWidth: .infinity).frame(height: 44)
                .overlay { CubbyStill(source: thumbnail).padding(7) }
                .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Tone.accent.opacity(0.24) : Color.black.opacity(0.35)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Tone.accent.opacity(0.8) : .clear, lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct CubbySkinPicker: View {
    @Binding var selection: String
    let skin: CubbySkin

    var body: some View {
        Text(L("Rengi"))
        LazyVGrid(columns: cubbyGridColumns, spacing: 6) {
            ForEach(CubbySkin.allCases, id: \.self) { option in
                CubbyTile(thumbnail: .skin(option),
                          title: option.title, selected: option == skin) {
                    selection = option.rawValue
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Rengi"))
    }
}

private struct CubbyPersonaPicker: View {
    @Binding var settings: Settings
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    var body: some View {
        Text(L("Tipler"))
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(CubbyPersona.all) { persona in
                let look = CubbyLook(mood: .idle, items: persona.items, skin: persona.skin)
                let selected = settings.cubbySkin == persona.skin
                    && Set(settings.cubbySabit) == Set(persona.items.map(\.rawValue))
                Button {
                    var next = settings
                    next.cubbySabit = persona.items.map(\.rawValue)
                    next.cubbyRenk = persona.skin.rawValue
                    settings = next
                } label: {
                    VStack(spacing: 5) {
                        CubbyStill(source: .look(look))
                            .frame(width: 29 * CubbyLive.aspect, height: 29)
                            .accessibilityHidden(true)
                        Text(persona.title)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(selected ? Tone.accent.opacity(0.24) : Color.black.opacity(0.35),
                                in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Kendi Cubby'ni giydir: her yuvaya bir eşya.
private struct CubbyPicker: View {
    @Binding var settings: Settings
    @State private var slot = CubbySlot.head

    private var look: CubbyLook {
        CubbyLook(mood: .idle, items: settings.cubbySabit.compactMap(CubbyItem.init), skin: settings.cubbySkin)
    }

    var body: some View {
        let preview = look
        let chosen = preview.items
        HStack(spacing: 16) {
            CubbyLive(look: preview, awake: false)
                .frame(width: 52 * CubbyLive.aspect, height: 52)
                .frame(width: 120, height: 84)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.4)))
            VStack(alignment: .leading, spacing: 9) {
                Text(chosen.isEmpty ? L("Sade Cubby") : chosen.map(\.title).joined(separator: " + ")).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                HStack(spacing: 8) {
                    Button(L("Karıştır")) { settings.cubbySabit = shuffled() }
                    Button(L("Sade yap")) { settings.cubbySabit = [] }.disabled(chosen.isEmpty)
                }
            }
        }
        Segments(title: L("Ne giysin?"), options: [(.head, L("Başına")), (.face, L("Yüzüne")), (.neck, L("Boynuna")), (.hand, L("Eline"))], selection: $slot)
        LazyVGrid(columns: cubbyGridColumns, spacing: 6) {
            ForEach(CubbyItem.all(in: slot), id: \.self) { item in
                CubbyTile(thumbnail: .item(item), title: item.title, selected: chosen.contains(item)) {
                    toggle(item)
                }
            }
        }
    }

    private func toggle(_ item: CubbyItem) {
        let chosen = look.items
        var l = chosen.filter { $0.slot != item.slot }
        if !chosen.contains(item) { l.append(item) }
        settings.cubbySabit = l.map(\.rawValue)
    }

    private func shuffled() -> [String] {
        CubbySlot.allCases.compactMap { slot in
            if (slot == .face || slot == .neck), !Bool.random() { return nil }
            return CubbyItem.all(in: slot).randomElement()?.rawValue
        }
    }
}

/// Cubby'nin bazı hâllerinin hareketsiz önizlemesi.
private struct Wardrobe: View {
    let skin: CubbySkin

    private let looks: [(String, CubbyLook)] = [
        ("Kodda", .init(mood: .idle, items: [.laptop])), ("Araştırmada", .init(mood: .idle, items: [.buyutec])),
        ("Oyunda", .init(mood: .idle, items: [.oyunkulakligi, .joystick])), ("Müzikte", .init(mood: .music, items: [.kulaklik])),
        ("Yağmurda", .init(mood: .idle, items: [.semsiye])), ("Yılbaşında", .init(mood: .idle, items: [.noel, .hediye])),
        ("Saçmalarken", .init(mood: .idle, items: [.yumurta, .tavuk])), ("Maçta", .init(mood: .idle, items: [.taraftar, .vuvuzela])),
        ("Golde", .init(mood: .happy, items: [.taraftar, .kupa])), ("Uykuda", .init(mood: .sleep, items: [.uykusapkasi, .ay])),
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
            ForEach(looks, id: \.0) { name, look in
                let preview = CubbyLook(mood: look.mood, items: look.items, skin: skin)
                VStack(spacing: 5) {
                    CubbyStill(source: .look(preview)).frame(width: 34 * CubbyLive.aspect, height: 34)
                    Text(L(name)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity).padding(.top, 12).padding(.bottom, 7)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
            }
        }
    }
}

private struct LevelsPermission: View {
    @ObservedObject var levels: Levels
    var body: some View {
        if !levels.trusted {
            AccessibilityPermission(text: L("Tuşları yakalamak için Erişilebilirlik izni gerekiyor. İzin verene kadar macOS'un kendi göstergesi çıkar."))
        }
    }
}

private struct AccessibilityPermission: View {
    let text: String
    var body: some View {
        HStack {
            Hint(text: text)
            Spacer()
            Button(L("İzin ver")) {
                Levels.askPermission()
                NotchController.openAccessibilitySettings()
            }
        }
    }
}

struct AppearancePane: View {
    @Binding var settings: Settings

    var body: some View {
        SettingsPage {
            SettingsSection("Cubby") {
                Toggle(L("Cubby çentikte görünsün"), isOn: $settings.kedi)
                Toggle(L("Konfeti"), isOn: $settings.konfeti)
                Toggle(L("Cubby selam versin"), isOn: $settings.selam)
                if settings.kedi {
                    Toggle(L("Cubby hep yerinde kalsın"), isOn: $settings.cubbyYeriSabit)
                    Hint(text: L("Maç skoru, toplantı ve şarj bilgisi sola geçer. Kapatırsan iki yana yayılır, o sırada Cubby gizlenir."))
                    Segments(title: L("Görünüşü"), options: [(true, L("Moduna göre")), (false, L("Hep aynı"))], selection: $settings.cubbyGiyinsin)
                    if !settings.cubbyGiyinsin { CubbyPersonaPicker(settings: $settings) }
                    CubbySkinPicker(selection: $settings.cubbyRenk, skin: settings.cubbySkin)
                    if settings.cubbyGiyinsin {
                        Toggle(L("Çalan müziğe göre giyinsin"), isOn: $settings.muzikTuruGiysi)
                        Hint(text: L("Spotify’da tür bulmak için sanatçı ve şarkı adı Apple’ın müzik aramasına gönderilir."))
                        Hint(text: L("İşine, havaya ve özel güne göre giyinir. Boşta üç saatte bir yeni bir tipe bürünür, arada başka eşyalar takar. Yalnız öndeki uygulamanın adına bakar."))
                        Wardrobe(skin: settings.cubbySkin)
                    } else {
                        CubbyPicker(settings: $settings)
                    }
                }
            }
            SettingsSection(L("Panel görünümü")) {
                HStack(spacing: 12) {
                    tile("siyah", L("Siyah"), [Color(hex: "#000000"), Color(hex: "#131318")])
                    tile("cam", L("Cam"), [Color(hex: "#1B1E27"), Color(hex: "#566079")])
                }
            }
            SettingsSection(L("Panel süsü")) {
                Dropdown(title: L("Köşeler ve ışıklar"), options: [("oto", L("Mevsime göre")), ("kapali", L("Kapalı"))] + PanelDecor.allCases.map { ($0.rawValue, $0.title) }, selection: $settings.panelSusu)
            }
        }
    }

    private func tile(_ id: String, _ title: String, _ colors: [Color]) -> some View {
        let on = settings.tema == id
        return Button { settings.tema = id } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)).frame(width: 130, height: 72)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.1)))
                    .overlay(alignment: .top) {
                        Capsule().fill(Color.black).frame(width: 40, height: 10).offset(y: 2)
                    }
                Text(title).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(on ? 1 : 0.6))
            }
            .padding(6)
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(on ? Tone.accent.opacity(0.8) : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

private struct PrompterPane: View {
    @ObservedObject var store: Store
    private let languages: [(String, String)] = [
        ("otomatik", "Metinden anla"), ("tr-TR", "Türkçe"), ("en-US", "İngilizce"),
        ("de-DE", "Almanca"), ("fr-FR", "Fransızca"), ("es-ES", "İspanyolca"),
    ]

    var body: some View {
        SettingsPage {
            SettingsSection(L("Metin")) {
                SliderRow(title: L("Kaydırma hızı"), value: binding(store, \.hiz), range: 8...220, unit: "px/s")
                SliderRow(title: L("Yazı boyu"), value: binding(store, \.yaziBoyu), range: 14...44, unit: "pt")
                HStack {
                    Text(L("Yazı rengi"))
                    Spacer()
                    ColorPicker(L("Yazı rengi"), selection: colorBinding(store, \.yaziRengi), supportsOpacity: false).labelsHidden()
                }
                StepperRow(title: L("Başlamadan önce geri sayım: %ld sn", store.settings.geriSayim), value: binding(store, \.geriSayim), range: 0...10)
            }
            SettingsSection(L("Panel")) {
                SliderRow(title: L("Genişlik"), value: binding(store, \.panelGenislik), range: 320...900, unit: "pt")
                SliderRow(title: L("Yükseklik"), value: binding(store, \.panelYukseklik), range: 60...320, unit: "pt")
            }
            SettingsSection(L("Ses")) {
                Toggle(L("Konuşurken parılda"), isOn: binding(store, \.sesParilti))
                HStack {
                    Text(L("Parıltı rengi"))
                    Spacer()
                    ColorPicker(L("Parıltı rengi"), selection: colorBinding(store, \.parlamaRengi), supportsOpacity: false).labelsHidden()
                }
                Toggle(L("Sesle takip (metin konuşmana göre kayar)"), isOn: binding(store, \.sesleTakip))
                Dropdown(title: L("Konuşma dili"), options: languages.map { ($0.0, L($0.1)) }, selection: binding(store, \.dil))
                Hint(text: L("Ses kaydedilmez. Tanıma Mac'in içinde yapılır."))
            }
            SettingsSection(L("Gizlilik")) {
                Toggle(L("Metin akarken ekran paylaşımında ve kayıtta gizle"), isOn: binding(store, \.paylasimdaGizle))
            }
        }
    }
}

private struct ShelfPane: View {
    @ObservedObject var store: Store

    var body: some View {
        SettingsPage {
            SettingsSection(L("Pano geçmişi")) {
                Toggle(L("Pano geçmişini tut (şifreler hariç)"), isOn: binding(store, \.panoGecmisi))
                Toggle(L("Cubby kapansa da hatırla"), isOn: binding(store, \.panoKalici))
                Segments(title: L("Kaç kopya tutulsun"), options: [50, 100, 200, 500].map { ($0, "\($0)") }, selection: binding(store, \.panoSinir))
                Hint(text: L("1Password, Bitwarden, Anahtar Zinciri ve Parolalar'dan kopyalananlar hiç kaydedilmez."))
            }
            SettingsSection(L("Dosya işlemleri")) {
                Hint(text: L("Dönüştürülen dosyalar İndirilenler/Cubby klasörüne kaydedilir. Asıl dosyaya dokunulmaz."))
            }
        }
    }
}

private struct WeatherPane: View {
    @ObservedObject var store: Store

    var body: some View {
        SettingsPage {
            SettingsSection(L("Hava")) {
                Toggle(L("Konumumu kullan"), isOn: binding(store, \.konumdanHava))
                if store.settings.konumdanHava, let location = AppDelegate.shared?.controller?.location {
                    WeatherLocationStatus(location: location)
                }
                HStack {
                    Text(store.settings.konumdanHava ? L("Yedek şehir") : L("Şehir"))
                    Spacer()
                    TextField(L("Şehir"), text: binding(store, \.sehir)).frame(width: 220)
                }
            }
            SettingsSection(L("Takımlar")) {
                Toggle(L("Maçtan 10 dk önce uyar"), isOn: binding(store, \.macUyari))
                Toggle(L("Skoru gizle"), isOn: binding(store, \.skorGizle))
                ForEach(Matches.presets, id: \.id) { t in
                    Toggle(isOn: Binding(
                        get: { store.settings.takimlar.contains(t.id) },
                        set: { on in
                            var l = store.settings.takimlar.filter { $0 != t.id }
                            if on { l.append(t.id) }
                            store.settings.takimlar = l
                        }
                    )) {
                        HStack(spacing: 8) {
                            TeamLogo(id: t.id, abbr: String(t.name.prefix(3)), size: 20)
                            Text(L(t.name))
                        }
                    }
                }
            }
        }
    }
}

private struct ShortcutsPane: View {
    @ObservedObject var snap: WindowSnap

    var body: some View {
        SettingsPage {
            SettingsSection {
                row(L("Başlat / duraklat"), "⌃⌥P")
                row(L("Kapat"), "⌃⌥.")
                row(L("Geri / ileri"), "⌃⌥↑  ⌃⌥↓")
                row(L("Pano geçmişi"), "⌃⌥V")
                row(L("Cubby’ye söyle"), "⌃⌥N")
                row(L("Ekrandan yazı al"), "⌃⌥S")
                row(L("Biçimsiz yapıştır"), "⌃⌥⇧V")
                row(L("Mikrofonu aç / kapat"), "⌃⌥M")
            }
            SettingsSection(L("Pencere hizalama")) {
                ForEach(SnapShortcut.allCases) { shortcut in
                    row(shortcut.title, shortcut.keys)
                    if let status = snap.shortcutFailures[shortcut] {
                        Hint(text: L("Kısayol kaydedilemedi (%ld). Başka bir uygulama kullanıyor olabilir.", Int(status)))
                    }
                }
            }
            SettingsSection(L("Panel üstündeyken")) {
                row(L("Satır geri / ileri"), "↑ ↓")
                row(L("Yavaş / hızlı"), "← →")
                row(L("Duraklat"), L("boşluk"))
                row(L("Kapat"), "Esc")
                row(L("Sonraki / önceki şarkı"), L("İki parmak kaydır"))
            }
        }
    }

    private func row(_ title: String, _ keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys).font(.system(.body, design: .rounded).weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Tone.well))
        }
    }
}

private struct AboutPane: View {
    var body: some View {
        SettingsPage {
            SettingsSection {
                HStack(spacing: 14) {
                    MascotView(height: 52)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Cubby").font(.title2.bold())
                        Text(L("Sürüm %@", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"))
                            .foregroundStyle(.white.opacity(0.55))
                        Text(L("Çentiğini, baktığın anda bilgi veren ve bir şey bıraktığın anda işi yapan bir çalışma alanına dönüştürür."))
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            SettingsSection(L("Gizlilik")) {
                Hint(text: L("Takvim, anımsatıcılar, pano, ekran süresi ve ses Mac’inden çıkmaz. Hava (yaklaşık konum veya şehir), piyasa, maç ve şarkı sözü için internet kullanılır. Müziğe göre giyinme açıkken Spotify’daki sanatçı ve şarkı adı türü bulmak için Apple’ın müzik aramasına gönderilir."))
            }
            SettingsSection(L("Teşekkürler")) {
                Hint(text: L("Şiirler: Masa (MIT, Ömer Bayram). Dosya işlemleri, pano ve ekran görüntüsü fikirleri: Nashi, ClipBoardLine, Tendedero (MIT, Orkun Işıtmak, Alejandro Buján). Günün kelimesi: VibeOS. Hava: Open-Meteo · Döviz: Truncgil · Maç: SportScore · Söz: LRCLIB."))
            }
        }
    }
}
