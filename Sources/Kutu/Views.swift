import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NotchRoot: View {
    @ObservedObject var c: NotchController
    @ObservedObject var p: Prompter
    @ObservedObject var store: Store
    @ObservedObject var voice: Voice
    @ObservedObject var claudePermissions: ClaudePermissionCards
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let size = c.shapeSize()
        let r = c.radii()
        let shape = NotchShape(top: r.top, bottom: r.bottom, displayScale: displayScale)
        let glowOn = p.active && store.settings.sesParilti && voice.listening
        let glow = Color(hex: store.settings.parlamaRengi)
        let lvl = glowOn ? voice.level : 0

        ZStack(alignment: .top) {
            shape
                .fill(LinearGradient(stops: [
                    .init(color: .black, location: 0), .init(color: .black, location: 0.2),
                    .init(color: c.expanded && store.settings.tema != "cam" ? Color(hex: "#101014") : .black, location: 1),
                ], startPoint: .top, endPoint: .bottom))
                .overlay(
                    shape
                        .stroke(glow.opacity(0.2 + 0.8 * lvl), lineWidth: 1.5)
                        .opacity(lvl > 0 ? 1 : 0)
                )
                .shadow(color: glow.opacity(0.85 * lvl), radius: 3 + 14 * lvl)
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .top) {
                    NotchMusicEdge(controller: c, rhythm: c.musicRhythm, savedMode: store.settings.muzikCizgisi,
                                   size: size, shape: shape)
                }

            // Kap kalıcı ve çentikle birlikte küçülür: giden cam da yazı da içinde kırpılır, dışarıda iz bırakmaz.
            Color.clear
                .frame(width: size.width, height: size.height)
                .background(alignment: .top) {
                    if c.expanded && store.settings.tema == "cam" {
                        ThemeBackground(theme: store.settings.tema, scene: store.settings.sahne, notchHeight: c.metrics.height)
                            .transition(.opacity.animation(.easeOut(duration: 0.08)))
                    }
                }
                .background(alignment: .top) {
                    if c.showingMusicCard {
                        GeometryReader { geometry in
                            let available = max(0, geometry.size.height - c.metrics.height)
                            RadialGradient(colors: [Color(cgColor: c.closedMusicTint.cgColor).opacity(0.23), .clear],
                                           center: UnitPoint(x: 36 / max(1, geometry.size.width), y: 0.5),
                                           startRadius: 0, endRadius: min(310, geometry.size.width * 0.9))
                                .frame(height: available)
                                .mask(alignment: .top) {
                                    VStack(spacing: 0) {
                                        LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom)
                                            .frame(height: 16)
                                        Color.white
                                    }
                                }
                                .padding(.top, c.metrics.height)
                        }
                        .transition(.swap)
                    }
                }
                .overlay(alignment: .top) {
                    if c.expanded, !c.windowSnap.dragging, let decor = PanelDecor.current(store.settings.panelSusu) {
                        PanelDecorView(decor: decor).padding(.horizontal, r.top).transition(.swap)
                    }
                }
                .overlay(alignment: .top) {
                    ZStack(alignment: .top) { content }
                        .environment(\.translucentPanel, c.expanded && store.settings.tema == "cam")
                        .padding(.horizontal, r.top)
                }
                .clipShape(shape)

            if c.expanded, !c.windowSnap.dragging, let decor = PanelDecor.current(store.settings.panelSusu) {
                PanelCorners(decor: decor)
                    .padding(.horizontal, r.top)
                    .frame(width: size.width, height: size.height, alignment: .bottom)
                    .transition(.swap)
            }

            if claudePermissions.current == nil, c.expanded || p.active,
               c.snapPermissionNotice || c.privacy.muteNotice != nil {
                Group {
                    if c.snapPermissionNotice {
                        SnapPermissionNotice()
                    } else if let notice = c.privacy.muteNotice {
                        MuteNoticeLabel(notice: notice)
                    }
                }
                .frame(height: 26)
                .background(.black, in: Capsule())
                .padding(.top, c.metrics.height)
            }

            // İçeriğin üstünde tek Cubby: panel açılıp kapanırken aynı yerde durur.
            if c.catVisible, claudePermissions.current == nil {
                let h = c.closedMascotHeight
                CubbyLive(look: c.catLook, awake: c.expanded, wave: c.effects.greeting?.id)
                    .frame(width: h * CubbyLive.aspect, height: h)
                    .offset(x: (c.metrics.width + c.rightSide) / 2 - c.closedShift, y: c.metrics.height - h)
                    .allowsHitTesting(false)
                    .accessibilityLabel("Cubby")
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .offset(x: c.closedShift)
        .overlay(alignment: .top) {
            if !c.expanded, !p.active, let pulse = c.effects.confetti {
                NotchConfetti().id(pulse)
                    .frame(width: 290, height: 175)
                    .offset(y: size.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: c.effectsCanShow) { _, closed in
            if closed { c.effects.showPending(in: c) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(c.windowSnap.dragging ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: c.modeKey)
        .animation(.easeOut(duration: 0.12), value: lvl)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var content: some View {
        if p.active {
            PrompterPanel(c: c, p: p, store: store, voice: voice)
                .transition(.opacity)
        } else if let request = claudePermissions.current {
            ClaudePermissionCard(request: request, count: claudePermissions.pending.count, skin: store.settings.cubbySkin) {
                claudePermissions.answer(request.id, $0)
            }
            .id(request.id)
            .padding(.top, c.metrics.height)
        } else if c.windowSnap.dragging {
            SnapTargets(hovered: c.windowSnap.hovered)
                .frame(width: c.snapTargetSize.width, height: c.snapTargetSize.height)
                .padding(.top, c.metrics.height + SnapLayout.inset)
                .transition(.opacity)
        } else if c.expanded {
            OpenPanel(c: c, store: store)
                .transition(.swap)
        } else {
            ClosedActivity(c: c, media: c.media, focus: c.focus, agenda: c.agenda, privacy: c.privacy)
                .transition(.swap)
        }
    }
}

struct MuteNoticeLabel: View {
    let notice: MuteNotice

    var body: some View {
        Text(notice.title)
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .allowsHitTesting(false)
    }
}

struct SnapPermissionNotice: View {
    var body: some View {
        HStack(spacing: 4) {
            Text(L("Pencereleri taşımak için Erişilebilirlik izni gerekiyor"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("·").accessibilityHidden(true)
            Button(L("Ayarlar")) { NotchController.openAccessibilitySettings() }
                .buttonStyle(.link)
        }
        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
    }
}

extension AnyTransition {
    /// Eski içerik hemen söner, sonra yenisi gelir. `.identity` kullanma: gideni animasyon bitene kadar ekranda tutuyor. İkisi aynı anda solarsa yazılar üst üste biner, iz bırakıyor gibi görünür.
    static let swap = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.09)),
        removal: .opacity.animation(.easeOut(duration: 0.05)))
}

// MARK: - Notch yanındaki üst şerit

/// Çentiğin solunda ve sağında kalan alana içerik koyar, ortayı boş bırakır.
struct NotchBar<L: View, R: View>: View {
    let metrics: NotchMetrics
    @ViewBuilder var left: L
    @ViewBuilder var right: R

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) { left }
                .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: metrics.hasNotch ? metrics.width + 16 : 0)
            HStack(spacing: 8) { right }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: metrics.height)
    }
}

// MARK: - Teleprompter paneli

struct PrompterPanel: View {
    @ObservedObject var c: NotchController
    @ObservedObject var p: Prompter
    @ObservedObject var store: Store
    @ObservedObject var voice: Voice

    var body: some View {
        VStack(spacing: 0) {
            NotchBar(metrics: c.metrics) {
                Text(timeString(p.elapsedSeconds))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.leading, 8)
            } right: {
                if p.following && p.wpm > 0 {
                    Text(p.fillers > 0 ? L("%ld k/dk · %ld ee", p.wpm, p.fillers) : L("%ld k/dk", p.wpm))
                        .monospacedDigit()
                        .foregroundStyle(paceColor)
                        .help(L("Konuşma hızın (dakikada kelime) ve dolgu sayısı"))
                }
                statusIcon.padding(.trailing, 8)
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))

            ZStack {
                PrompterRepresentable(prompter: p)
                    .padding(.horizontal, 14)
                    .opacity(p.countdown > 0 ? 0.25 : 1)

                if p.countdown > 0 {
                    Text("\(p.countdown)")
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: p.countdown)
                }
                if p.finished {
                    VStack {
                        Spacer()
                        Text(summary)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                            .padding(.bottom, 4)
                    }
                }
            }
            .frame(height: store.settings.panelYukseklik)

            if c.hovering {
                controls
                    .frame(height: 40)
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder private var statusIcon: some View {
        if let problem = voice.problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .labelStyle(.iconOnly)
                .foregroundStyle(.orange)
                .help(problem)
        } else if voice.listening {
            Image(systemName: p.following ? "waveform" : "mic.fill")
                .foregroundStyle(.white.opacity(0.35 + 0.65 * voice.level))
        } else if p.userPaused || (p.hoverPaused && !p.following) {
            Image(systemName: "pause.fill").foregroundStyle(.white.opacity(0.5))
        }
    }

    private var controls: some View {
        HStack(spacing: 4) {
            CircleButton(icon: "backward.end.fill", help: L("Baştan")) { p.restart() }
            CircleButton(icon: "chevron.up", help: L("Geri (↑)")) { p.nudge(-1) }
            CircleButton(icon: p.userPaused || p.finished ? "play.fill" : "pause.fill", help: L("Duraklat (boşluk)"), prominent: true) {
                p.togglePause()
            }
            CircleButton(icon: "chevron.down", help: L("İleri (↓)")) { p.nudge(1) }

            Divider().frame(height: 16).overlay(Color.white.opacity(0.15)).padding(.horizontal, 4)

            if p.following {
                Text(L("Sesle"))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 70)
            } else {
                CircleButton(icon: "minus", help: L("Yavaş (←)")) { p.changeSpeed(-6) }
                Text("\(Int(store.settings.hiz))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 26)
                CircleButton(icon: "plus", help: L("Hızlı (→)")) { p.changeSpeed(6) }
            }

            CircleButton(icon: "waveform", help: L("Sesle takip"), active: p.following) {
                p.setFollowing(!p.following)
            }

            Spacer(minLength: 0)
            CircleButton(icon: "xmark", help: L("Kapat (Esc)")) { c.stopPrompter() }
        }
        .padding(.horizontal, 12)
    }

    /// 110–160 k/dk rahat dinlenir; dışı uyarı rengi.
    private var paceColor: Color {
        switch p.wpm {
        case ..<100: return Color(hex: "#7CC4FF")
        case 100...165: return .white.opacity(0.6)
        default: return Color(hex: "#FFB86B")
        }
    }

    private var summary: String {
        var parts = [L("Bitti"), timeString(p.elapsedSeconds)]
        if p.following, p.averageWPM > 0 { parts.append(L("ort. %ld k/dk", p.averageWPM)) }
        if p.following { parts.append(p.fillers == 0 ? L("dolgu yok") : L("%ld dolgu", p.fillers)) }
        parts.append(L("baştan: boşluk"))
        return parts.joined(separator: " · ")
    }

    private func timeString(_ s: Int) -> String {
        String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct CircleButton: View {
    let icon: String
    var help: String = ""
    var prominent = false
    var active = false
    var minimumSize: CGFloat = 0
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: prominent ? 12 : 10.5, weight: .bold))
                .foregroundStyle(prominent ? Color.black : (active ? Color.black : Color.white.opacity(hover ? 1 : 0.75)))
                .frame(width: max(minimumSize, prominent ? 30 : 26), height: max(minimumSize, prominent ? 30 : 26))
                .background(
                    Circle().fill(prominent ? Color.white : (active ? Color(hex: "#7CC4FF") : Color.white.opacity(hover ? 0.16 : 0.08)))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
    }
}

// MARK: - Açık panel

/// Her sekme tek soruya cevap verir; aynı şey iki sekmede durmaz.
enum PanelTab: String, CaseIterable {
    case ana, raf, pano, ajanda, odak, prompter, kullanim, piyasa, mac

    var title: String {
        switch self {
        case .ana: return L("Ana")
        case .raf: return L("Dosyalar")
        case .pano: return L("Pano")
        case .ajanda: return L("Ajanda")
        case .odak: return L("Odak")
        case .prompter: return L("Metin oku")
        case .kullanim: return L("Yapay zekâ")
        case .piyasa: return L("Piyasa")
        case .mac: return L("Mac")
        }
    }

    /// Sekme ilk açıldığında bir kez gösterilen açıklama.
    var tip: String {
        switch self {
        case .ana: return L("Günün tek bakışta: hava, çalan şarkı, sıradaki işin. Alttaki dört düğme tek tıkla çalışır.")
        case .raf: return L("Dosyayı çentiğe sürükle. Soldan birini seç, sağdan ne yapılacağına bas: JPG yap, küçült, arka planını sil, yazısını al.")
        case .pano: return L("⌘C ile kopyaladığın her şey burada birikir. Birine tıkla, yeniden kopyalansın. ⌃⌥V burayı her yerden açar.")
        case .ajanda: return L("Bugünkü toplantıların, yapılacakların ve notun. Yapılacaklar Apple Anımsatıcılar ile aynıdır.")
        case .odak: return L("Süre seç, çalış; kalan süre çentik kapalıyken de görünür. Sağda bugün hangi uygulamada ne kadar kaldığın var.")
        case .prompter: return L("Metnini yapıştır, Başlat'a bas: kameranın hemen altında akar, video çekerken gözün kaymaz.")
        case .kullanim: return L("Claude ve Codex ne yapıyor, limitin ne kadar kaldı. Bir oturuma tıkla, adımlarını canlı izle.")
        case .piyasa: return L("Döviz ve altın kalemlerini düzenle, istersen kendi anahtarınla hisseleri takip et.")
        case .mac: return L("Pil, diskler, ses çıkışı, Mac'i uyanık tutma ve yer açma.")
        }
    }

    /// Fareyle üstüne gelince: sekmede ne var.
    var hint: String {
        switch self {
        case .ana: return L("Hava, çalan şarkı, sıradaki işler")
        case .raf: return L("Dosya beklet, dönüştür; ekran görüntüleri")
        case .pano: return L("Kopyaladığın yazı, bağlantı ve resimler")
        case .ajanda: return L("Takvim, yapılacaklar, not, geri sayım")
        case .odak: return L("Odak sayacı ve ekran süresi")
        case .prompter: return L("Kameranın altında akan metin")
        case .kullanim: return L("Claude ve Codex: durum ve limitler")
        case .piyasa: return L("Döviz, altın, endeks ve hisseler")
        case .mac: return L("Pil, diskler, ses çıkışı, uyanık tut, yer aç")
        }
    }

    var icon: String {
        switch self {
        case .ana: return "house.fill"
        case .raf: return "folder.fill"
        case .pano: return "doc.on.clipboard.fill"
        case .ajanda: return "checklist"
        case .odak: return "timer"
        case .prompter: return "text.alignleft"
        case .kullanim: return "sparkles"
        case .piyasa: return "chart.line.uptrend.xyaxis"
        case .mac: return "laptopcomputer"
        }
    }

    /// Ayarlar'da kapatılanlar ve bu Mac'te karşılığı olmayanlar görünmez.
    static func visible(_ s: Settings) -> [PanelTab] {
        allCases.filter {
            if $0 == .ana { return true }
            if $0 == .piyasa { return s.piyasaSekmesi }
            return !s.gizliSekmeler.contains($0.rawValue) && ($0 != .kullanim || AgentWatch.installed)
        }
    }
}

struct OpenPanel: View {
    @ObservedObject var c: NotchController
    @ObservedObject var store: Store
    @ObservedObject var mirror: Mirror
    @ObservedObject var picker: ScreenPick
    @State private var dropTarget = false
    @State private var zoneActive = false
    @State private var zoneHover: Int?
    @State private var zoneActions: [FileAction] = []
    @State private var zoneFiles = 0
    @State private var dropSize = CGSize(width: 700, height: 260)

    init(c: NotchController, store: Store) {
        self.c = c
        self.store = store
        self.mirror = c.mirror
        self.picker = c.picker
    }

    var body: some View {
        VStack(spacing: 8) {
            // Çentik şeridi: yalnız iki yana sığan, yazılı şeyler (ortası çentiğin arkasında kalır).
            NotchBar(metrics: c.metrics) {
                LabeledChip(icon: "text.viewfinder", title: L("Ekrandan yazı al"), active: c.pickIntro,
                            help: L("Ekranda bir yeri çerçevele: yazısını kopyala, çevir, özetlet (⌃⌥S)")) { c.grabText() }
                .padding(.leading, 10)
            } right: {
                if mirror.visible {
                    LabeledChip(icon: "camera.fill", title: L("Aynayı kapat"), active: true) { mirror.visible = false }
                }
                LabeledChip(icon: c.pinned ? "pin.fill" : "pin", title: c.pinned ? L("Sabit") : L("Sabitle"), active: c.pinned,
                            help: L("Fare çıkınca kapanmasın")) { c.setPinned(!c.pinned) }
                LabeledChip(icon: "gearshape.fill", title: L("Ayarlar"), active: c.settingsOpen) { if c.settingsOpen { c.closeOverlays() } else { c.openSettings() } }
                    .padding(.trailing, 10)
            }
            .padding(.top, 2)

            // Sekmeler çentiğin altında, tam genişlikte: her biri simge + ad.
            HStack(spacing: 3) {
                ForEach(PanelTab.visible(store.settings), id: \.self) { t in
                    let on = c.tab == t && !c.overlayOpen
                    Button { c.closeOverlays(); c.tab = t } label: {
                        HStack(spacing: 5) {
                            Image(systemName: t.icon).font(.system(size: 10.5, weight: .bold))
                            Text(t.title).font(.system(size: 11.5, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(Color.white.opacity(on ? 1 : 0.66))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(on ? 0.17 : 0)))
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                    .help(t.hint)
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
            .animation(.snappy(duration: 0.2), value: c.tab)

            if c.showTip {
                TabTip(tab: c.tab) { withAnimation(.snappy) { c.markTipSeen(c.tab) } }
                    .frame(height: NotchController.tipHeight - 8)
                    .id(c.tab)
                    .transition(.opacity)
            }

            ZStack(alignment: .top) {
                Group {
                    if mirror.visible {
                        MirrorPanel(mirror: mirror)
                    } else if c.settingsOpen {
                        SettingsView(store: store)
                    } else if c.pickIntro {
                        PickIntro { c.startFirstGrab() }
                    } else if picker.pick != nil {
                        ScreenPickPanel(picker: picker, ai: picker.ai, agenda: c.agenda) { c.shelvePick($0) }
                    } else {
                        switch c.tab {
                        case .ana: HomeTab(c: c, media: c.media, agenda: c.agenda)
                        case .raf: FilesTab(shelf: c.shelf, screenshots: c.screenshots)
                        case .pano: ClipboardTab(clipboard: c.clipboard, agenda: c.agenda, store: store, controller: c)
                        case .ajanda: AgendaTab(c: c, store: store, agenda: c.agenda, dictation: c.dictation)
                        case .odak: FocusTab(focus: c.focus, screenTime: c.screenTime, agenda: c.agenda)
                        case .kullanim: UsageTab(c: c)
                        case .prompter: ScriptTab(c: c, store: store)
                        case .piyasa:
                            if store.settings.piyasaSekmesi {
                                MarketTab(c: c, store: store, market: c.market, stocks: c.stockQuotes)
                            } else {
                                HomeTab(c: c, media: c.media, agenda: c.agenda)
                            }
                        case .mac: MacTab(c: c)
                        }
                    }
                }
                .transition(.swap)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { dropSize = g.size }
                    .onChange(of: g.size) { _, n in dropSize = n }
            })
            .overlay {
                if dropTarget || zoneActive {
                    DropZonesView(actions: zoneActions, hovered: zoneHover, fileCount: zoneFiles)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if let completion = c.captureTimers.completion { CaptureTimerNotice(text: completion) }
            }
            .onDrop(of: [.fileURL], delegate: ZoneDropDelegate(
                size: dropSize, actions: $zoneActions, hovered: $zoneHover, active: $zoneActive, fileCount: $zoneFiles
            ) { zone, urls in
                handleDrop(zone, urls)
            })
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
        // Üst şeritte bırakılırsa da kaybolmasın: rafa koy.
        .onDrop(of: [.fileURL], isTargeted: $dropTarget) { providers in
            Shelf.loadURLs(from: providers) { urls in
                MainActor.assumeIsolated { handleDrop(-1, urls) }
            }
            return true
        }
        .onChange(of: dropTarget) { _, on in
            guard on, !zoneActive else { return }
            let urls = FileAction.draggedURLs()
            zoneActions = FileAction.quick(for: urls)
            zoneFiles = urls.count
            zoneHover = nil
        }
    }

    private func handleDrop(_ zone: Int, _ urls: [URL]) {
        guard !urls.isEmpty else { return }
        mirror.visible = false
        if zone >= 0, zone < zoneActions.count {
            c.shelf.perform(zoneActions[zone], on: urls)
        } else {
            c.shelf.add(urls)
        }
        c.tab = .raf
    }
}

struct ScriptTab: View {
    @ObservedObject var c: NotchController
    @ObservedObject var store: Store

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            list.frame(width: 172)
            editor
        }
    }

    private var list: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                SmallButton(icon: "plus", title: L("Yeni")) { store.newScript() }
                SmallButton(icon: "square.and.arrow.down", title: L("İçe al")) { importFile() }
            }
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(store.scripts) { s in
                        ScriptRow(script: s, selected: s.id == store.selectedID)
                            .onTapGesture { store.selectedID = s.id }
                            .contextMenu {
                                Button(L("Kopyasını oluştur")) { store.duplicate(s.id) }
                                Button(L("Sil"), role: .destructive) { store.delete(s.id) }
                            }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(L("Başlık"), text: Binding(
                get: { store.selected?.title ?? "" },
                set: { v in store.updateSelected { $0.title = v } }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(.white)

            TextEditor(text: Binding(
                get: { store.selected?.body ?? "" },
                set: { v in store.updateSelected { $0.body = v } }
            ))
            .font(.system(size: 12.5))
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))

            HStack(spacing: 8) {
                Button(action: c.startSelected) {
                    Label(L("Başlat"), systemImage: "play.fill")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: .command)
                .help(L("Başlat (⌘↩ ya da ⌃⌥P)"))

                Text(stats)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .monospacedDigit()

                Spacer(minLength: 0)

                ToggleChip(title: L("Sesle takip"), icon: "waveform", isOn: Binding(
                    get: { store.settings.sesleTakip }, set: { store.settings.sesleTakip = $0 }
                ))
                ToggleChip(title: L("Konuşunca parla"), icon: "sparkles", isOn: Binding(
                    get: { store.settings.sesParilti }, set: { store.settings.sesParilti = $0 }
                ))
            }
        }
    }

    private var stats: String {
        let body = store.selected?.body ?? ""
        let n = body.split { $0.isWhitespace || $0.isNewline }.count
        let minutes = Double(n) / 140
        let dur = minutes < 1 ? L("%ld sn", max(1, Int(minutes * 60))) : L("%ld dk", Int(minutes.rounded()))
        return L("%ld kelime · ~%@", n, dur)
    }

    private func importFile() {
        c.setPinned(true)
        let panel = NSOpenPanel()
        var types: [UTType] = [.plainText, .rtf]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = true
        panel.message = L("Okunacak metin dosyalarını seç")
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { resp in
            MainActor.assumeIsolated {
                defer { c.setPinned(false) }
                guard resp == .OK else { return }
                for url in panel.urls {
                    if let text = Self.readText(url) {
                        store.newScript(title: url.deletingPathExtension().lastPathComponent, body: text)
                    }
                }
            }
        }
    }

    private static func readText(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        if ext == "docx" || ext == "rtf" || ext == "doc" {
            return (try? NSAttributedString(url: url, options: [:], documentAttributes: nil))?.string
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}

struct ScriptRow: View {
    let script: Script
    let selected: Bool
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(script.title.isEmpty ? L("Adsız") : script.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(selected ? 1 : 0.8))
                .lineLimit(1)
            Text(script.body.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color.white.opacity(selected ? 0.13 : (hover ? 0.06 : 0)))
        )
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

struct SmallButton: View {
    let icon: String
    let title: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(hover ? 1 : 0.75))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(hover ? 0.14 : 0.07)))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct ToggleChip: View {
    let title: String
    let icon: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(isOn ? Color.black : Color.white.opacity(0.7))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(isOn ? Color(hex: "#7CC4FF") : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }
}


// MARK: - Tema

/// Panel arkası: buzlu cam. Üst şerit siyah kalır, çentikle kaynaşsın.
struct ThemeBackground: View {
    let theme: String
    let scene: String
    let notchHeight: CGFloat

    var body: some View {
        ZStack {
            VisualEffect()
            // Çok duraklı geçiş: siyah şeritten cama inerken çizgi görünmesin.
            LinearGradient(stops: [
                .init(color: .black, location: 0), .init(color: .black, location: 0.09),
                .init(color: .black.opacity(0.86), location: 0.2), .init(color: .black.opacity(0.64), location: 0.36),
                .init(color: .black.opacity(0.48), location: 0.58), .init(color: .black.opacity(0.4), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}


/// Simge + yazı: ilk kez kullanan da ne olduğunu anlasın.
struct LabeledChip: View {
    let icon: String
    let title: String
    var active = false
    var help: String? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(title).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1)
            }
            .foregroundStyle(active ? Color(hex: "#BFE1FF") : Color.white.opacity(hover ? 1 : 0.78))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(active ? Tone.accent.opacity(0.24) : Color.white.opacity(hover ? 0.16 : 0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help ?? title)
    }
}

/// Sekmenin ne işe yaradığını bir kez söyleyen ince şerit. Kapatınca bir daha çıkmaz.
struct TabTip: View {
    let tab: PanelTab
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: tab.icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color(hex: "#7CC4FF"))
            Text(tab.tip)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) {
                Text(L("Anladım"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(hex: "#BFE1FF"))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Tone.accent.opacity(0.24)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: "#7CC4FF").opacity(0.12)))
    }
}
