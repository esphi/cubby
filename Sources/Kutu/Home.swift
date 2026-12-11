import AppKit
import SwiftUI

// MARK: - Ana sekme: günün özeti tek bakışta

struct HomeTab: View {
    @ObservedObject var c: NotchController
    @ObservedObject var media: NowPlaying
    @ObservedObject var agenda: Agenda

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                HeroCard(c: c, weather: c.weather, store: c.store)
                if !c.downloads.steam.items.isEmpty {
                    SteamDownloadCard(items: c.downloads.steam.items).frame(height: 96)
                }
            }
            .frame(width: 236)
            VStack(spacing: 10) {
                NowPlayingModule(media: media, radio: c.radio, radioEnabled: c.store.settings.radyo)
                // Şiir ve kelime derlemesi Türkçe.
                if !Lang.isEnglish { DailyCard(daily: c.daily).frame(height: 126) }
            }
            VStack(spacing: 10) {
                UpNextModule(c: c, agenda: agenda)
                QuickActions(c: c)
                    .frame(height: 82)
            }
            .frame(width: 256)
        }
    }
}

/// Saat, selam, hava ve en yakın geri sayım.
private struct HeroCard: View {
    @ObservedObject var c: NotchController
    @ObservedObject var weather: Weather
    @ObservedObject var store: Store

    var body: some View {
        Card {
            ZStack(alignment: .bottomTrailing) {
                TimelineView(.everyMinute) { ctx in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.greeting(ctx.date))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                        Text(clock(ctx.date))
                            .font(.system(size: 46, weight: .bold, design: .rounded).monospacedDigit())
                            .padding(.top, -2)
                        Text(Self.date(ctx.date))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer(minLength: 6)
                        weatherLine.padding(.bottom, 6)
                        if let n = weather.now, !n.hours.isEmpty {
                            HStack(spacing: 0) {
                                ForEach(n.hours, id: \.date) { h in
                                    VStack(spacing: 3) {
                                        Text(clock(h.date).prefix(2) + "")
                                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(.white.opacity(0.55))
                                        Image(systemName: Weather.symbol(h.code, day: h.isDay))
                                            .symbolRenderingMode(.multicolor)
                                            .font(.system(size: 12))
                                            .frame(height: 15)
                                        Text("\(Int(h.temp.rounded()))°")
                                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(.white.opacity(0.8))
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            Spacer(minLength: 6)
                        }
                        MarketLine(c: c, market: c.market)
                        if let cd = store.upcomingCountdowns.first {
                            HStack(spacing: 5) {
                                Image(systemName: "hourglass").font(.system(size: 10, weight: .bold))
                                Text(cd.daysLeft == 0 ? L("%@ bugün", cd.title) : L("%@ · %ld gün", cd.title, cd.daysLeft))
                                    .lineLimit(1)
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(cd.daysLeft <= 3 ? Color(hex: "#FFB86B") : .white.opacity(0.7))
                            .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .onAppear { c.location.showWeather() }
    }

    @ViewBuilder private var weatherLine: some View {
        if let n = weather.now {
            HStack(spacing: 6) {
                Image(systemName: Weather.symbol(n.code, day: n.isDay)).symbolRenderingMode(.multicolor)
                Text("\(Int(n.temp.rounded()))° · \(n.place)").lineLimit(1)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
        } else if store.settings.konumdanHava && store.settings.sehir.isEmpty {
            Button {
                if c.location.denied { AppDelegate.shared?.showSettings() } else { c.location.showWeather() }
            } label: {
                Label(c.location.denied ? L("Konum kapalı · şehir yaz") : L("Konumunla hava"), systemImage: "location.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: "#7CC4FF"))
            }
            .buttonStyle(.plain)
        }
    }

    static func greeting(_ d: Date) -> String {
        switch Calendar.current.component(.hour, from: d) {
        case 5..<12: return L("Günaydın")
        case 12..<18: return L("İyi günler")
        case 18..<23: return L("İyi akşamlar")
        default: return L("İyi geceler")
        }
    }

    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = trLocale
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f.string(from: d)
    }
}

struct WeatherLocationStatus: View {
    @ObservedObject var location: Location

    var body: some View {
        HStack {
            Text(status).lineLimit(1)
            Spacer()
            if location.denied {
                Button(L("Ayarları aç")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                Button(L("Şimdi kontrol et")) { location.showWeather(manually: true) }
                    .disabled(location.checking)
            }
        }
        .onAppear { location.showWeather() }
    }

    private var status: String {
        if location.denied { return L("Konum izni kapalı") }
        if location.checking { return L("Konum kontrol ediliyor…") }
        if location.failedAt != nil, location.fix == nil { return L("Konum alınamadı") }
        guard let fix = location.fix else { return L("Konum henüz kontrol edilmedi") }
        let place = (fix.language == Lang.code ? fix.place : nil) ?? L("Konumum")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.isEnglish ? "en_US" : "tr_TR")
        formatter.setLocalizedDateFormatFromTemplate(Calendar.current.isDateInToday(fix.checked) ? "jm" : "MMMdjm")
        if !Lang.isEnglish, Calendar.current.isDateInToday(fix.checked) { formatter.dateFormat = "HH.mm" }
        let time = formatter.string(from: fix.checked)
        return Calendar.current.isDateInToday(fix.checked)
            ? L("%@ · son kontrol bugün %@", place, time)
            : L("%@ · son kontrol %@", place, time)
    }
}

/// Çalan şarkı (küçük); yoksa çalar açma düğmeleri.
private struct NowPlayingModule: View {
    @ObservedObject var media: NowPlaying
    @ObservedObject var radio: Radio
    let radioEnabled: Bool
    @State private var radioOpen = false

    var body: some View {
        Card {
            if radioEnabled, radioOpen, !media.playing {
                RadioBrowserPanel(radio: radio) { radioOpen = false }
            } else if radioEnabled, let station = radio.current {
                VStack(alignment: .leading, spacing: 8) {
                    RadioPlayback(radio: radio, station: station)
                    radioButton
                }
            } else if let t = media.track {
                HStack(alignment: .top, spacing: 12) {
                    art.frame(width: 58, height: 58).onTapGesture { media.openApp() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.title).font(.system(size: 13.5, weight: .bold, design: .rounded)).lineLimit(1)
                        Text(t.artist).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        Spacer(minLength: 2)
                        HStack(spacing: 8) {
                            RewindButton(media: media)
                            CircleButton(icon: "backward.fill", help: L("Önceki")) { media.previous() }
                            CircleButton(icon: media.playing ? "pause.fill" : "play.fill", help: L("Çal / duraklat"), prominent: true) { media.playPause() }
                            CircleButton(icon: "forward.fill", help: L("Sonraki")) { media.next() }
                        }
                    }
                }
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    let pos = media.position
                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12))
                                Capsule().fill(Color.white.opacity(0.85))
                                    .frame(width: g.size.width * CGFloat(t.duration > 0 ? min(1, pos / t.duration) : 0))
                            }
                        }
                        .frame(height: 3)
                        Text(media.currentLyric(at: pos) ?? " ")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                }
                .padding(.top, 8)
                if radioEnabled, !media.playing { radioButton }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "music.note").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.55))
                        Text(L("Şu an bir şey çalmıyor"))
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Text(L("Çalınca kapak, sözler ve kontroller burada; Cubby de ritme girer."))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        PlayerButton(name: "Spotify", bundle: "com.spotify.client")
                        PlayerButton(name: "Music", bundle: "com.apple.Music")
                        if radioEnabled { radioButton }
                    }
                }
            }
        }
        .onChange(of: media.playing) { _, playing in
            if playing { radioOpen = false }
        }
        .onChange(of: radioEnabled) { _, enabled in
            if !enabled { radioOpen = false }
        }
    }

    private var radioButton: some View {
        Button(L("Radyo"), systemImage: "radio") { radioOpen = true }
            .font(.system(size: 11, weight: .semibold))
    }

    @ViewBuilder private var art: some View {
        if let img = media.artwork {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        } else {
            RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.08))
                .overlay(Image(systemName: "music.note").foregroundStyle(.white.opacity(0.55)))
        }
    }
}

private struct PlayerButton: View {
    let name: String
    let bundle: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            Button { NSWorkspace.shared.openApplication(at: url, configuration: .init()) } label: {
                HStack(spacing: 5) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 14, height: 14)
                    Text(name).font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Sıradaki etkinlikler ve işler.
private struct UpNextModule: View {
    @ObservedObject var c: NotchController
    @ObservedObject var agenda: Agenda

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    CardTitle(text: L("Sıradaki"))
                    Spacer()
                    if agenda.calendarAllowed {
                        Button { agenda.openCalendarApp() } label: {
                            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !agenda.calendarAllowed {
                    Text(L("Takvimini bağla, toplantıdan önce çentik haber versin."))
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    Button { agenda.connectCalendar() } label: {
                        Text(L("Takvimi bağla")).font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: "#7CC4FF"))
                    }
                    .buttonStyle(.plain)
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        VStack(alignment: .leading, spacing: 6) {
                            let list = agenda.events.prefix(2)
                            if list.isEmpty {
                                Text(L("Takvimde bir şey yok.")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                            }
                            ForEach(Array(list)) { e in EventRow(item: e, now: ctx.date) }
                        }
                    }
                }
                MatchLine(matches: c.matches, store: c.store)
                let todos = agenda.homeTodos.prefix(2)
                if agenda.remindersAllowed, !todos.isEmpty {
                    Divider().overlay(Color.white.opacity(0.08))
                    ForEach(todos) { TodoRow(todo: $0, agenda: agenda, onFocus: c.focusOn) }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Tek dokunuşla en sık işler.
private struct QuickActions: View {
    @ObservedObject var c: NotchController

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                action("timer", c.focus.running ? c.focus.remainingText : L("%ld dk odak", c.focus.lastWorkMinutes), active: c.focus.running) {
                    if c.focus.running { c.tab = .odak } else { c.focus.start(minutes: c.focus.lastWorkMinutes) }
                }
                action("mic.fill", L("Sesli not"), active: c.dictation.active) {
                    c.tab = .ajanda
                    if !c.dictation.active { c.dictation.start(language: c.store.settings.dil) }
                }
            }
            GridRow {
                action("cup.and.saucer.fill", c.awake.active ? L("Uyanık") : L("Uyanık tut"), active: c.awake.active) {
                    if c.awake.active { c.awake.stop() } else { c.awake.start(minutes: nil) }
                }
                .help(L("Mac uyumasın; kapatana kadar sürer"))
                action("camera.fill", L("Ayna")) { c.mirror.visible = true }
                    .help(L("Görüşmeden önce kendine kameradan bak"))
            }
        }
    }

    private func action(_ icon: String, _ title: String, active: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .bold))
                Text(title).font(.system(size: 11.5, weight: .semibold, design: .rounded)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(active ? Color.black : .white.opacity(0.85))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 11).fill(active ? Color(hex: "#7CC4FF") : Color.white.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }
}


/// Dolar · Euro · Altın tek satır.
private struct MarketLine: View {
    @ObservedObject var c: NotchController
    @ObservedObject var market: Market

    var body: some View {
        Button {
            c.store.settings.piyasaSekmesi = true
            c.tab = .piyasa
        } label: {
            HStack(spacing: 8) {
                if !Market.homeItems.contains(where: { market.rates[$0] != nil }) { Text(L("Piyasa")) }
                ForEach(Market.homeItems) { item in
                    if let rate = market.rates[item] {
                        HStack(spacing: 2) {
                            Text(item == .USD ? "$" : item == .EUR ? "€" : L("Altın"))
                                .foregroundStyle(.white.opacity(0.6))
                            Text(String(DayText.money(rate.value).dropFirst()))
                                .foregroundStyle(rate.change >= 0 ? Color(hex: "#9FE8B8") : Color(hex: "#FFA39B"))
                        }
                    }
                }
            }
            .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Piyasa sekmesini aç"))
        .task {
            await market.watchRates { c.expanded && !c.overlayOpen && c.tab == .ana && !c.windowSnap.dragging }
        }
    }
}

/// Canlı ya da sıradaki maç tek satır (takım seçilmişse).
private struct MatchLine: View {
    @ObservedObject var matches: Matches
    @ObservedObject var store: Store
    @State private var scoreHovered = false

    var body: some View {
        if !store.settings.takimlar.isEmpty, let m = matches.live ?? matches.today.first ?? matches.next,
           m.date.timeIntervalSinceNow < 3 * 86400 {
            HStack(spacing: 6) {
                TeamLogo(id: m.home.id, abbr: m.home.abbr, size: 16)
                Text("\(m.home.abbr.isEmpty ? m.home.name : m.home.abbr) \(m.state == "pre" ? "–" : (store.settings.skorGizle && !scoreHovered ? "•–•" : "\(m.home.score ?? "0")–\(m.away.score ?? "0")")) \(m.away.abbr.isEmpty ? m.away.name : m.away.abbr)")
                    .lineLimit(1)
                    .help("\(m.home.name) – \(m.away.name)")
                TeamLogo(id: m.away.id, abbr: m.away.abbr, size: 16)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(DayText.status(m)).foregroundStyle(.white.opacity(0.55)).fixedSize()
                    SportScoreLink()
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(m.state == "in" ? Color(hex: "#7EE0A1") : .white.opacity(0.8))
            .onHover { scoreHovered = $0 }
        }
    }
}
