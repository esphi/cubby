import SwiftUI

struct RadioBrowserPanel: View {
    @ObservedObject var radio: Radio
    let close: () -> Void
    @AppStorage("radyoUlke") private var country = Locale.current.region?.identifier ?? "TR"
    @State private var query = ""
    @State private var favoritesOnly = false
    @State private var results: [RadioStation] = []
    @State private var loading = false
    @State private var failed = false
    @State private var request: Task<Void, Never>?

    private var countries: [(code: String, name: String)] {
        let locale = Locale(identifier: Lang.code)
        return Locale.Region.isoRegions.filter { $0.identifier.count == 2 }.compactMap { region in
            locale.localizedString(forRegionCode: region.identifier).map { (region.identifier, $0) }
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                CardTitle(text: L("Radyo"), icon: "radio")
                Spacer()
                Button { favoritesOnly.toggle() } label: {
                    Image(systemName: favoritesOnly ? "star.fill" : "star")
                }
                .help(L("Radyo favorileri"))
                .accessibilityLabel(L("Radyo favorileri"))
                Button(action: close) { Image(systemName: "xmark") }
                    .help(L("Radyo listesini kapat"))
                    .accessibilityLabel(L("Radyo listesini kapat"))
            }
            .buttonStyle(.plain)
            if let station = radio.current {
                RadioPlayback(radio: radio, station: station)
            } else if radio.playbackFailed {
                Text(L("Radyo yayını açılamadı")).font(.caption).foregroundStyle(.secondary)
            }
            if !favoritesOnly {
                Picker(L("Radyo ülkesi"), selection: $country) {
                    ForEach(countries, id: \.code) { option in Text(option.name).tag(option.code) }
                }
                .labelsHidden()
                HStack(spacing: 6) {
                    TextField(L("İstasyon ara"), text: $query).onSubmit(load)
                    Button(action: load) { Image(systemName: "magnifyingglass") }
                        .help(L("Ara"))
                        .accessibilityLabel(L("Ara"))
                }
            }
            if loading && !favoritesOnly {
                ProgressView().controlSize(.small).accessibilityLabel(L("İstasyonlar yükleniyor"))
            } else if failed && !favoritesOnly {
                Button(L("İstasyonlar alınamadı · Yenile"), action: load).font(.caption)
            } else {
                stationList(favoritesOnly ? radio.favorites : results)
            }
        }
        .font(.system(size: 11.5))
        .onAppear(perform: load)
        .onDisappear { request?.cancel() }
        .onChange(of: country) { _, _ in load() }
    }

    private func stationList(_ stations: [RadioStation]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 7) {
                if stations.isEmpty {
                    Text(favoritesOnly ? L("Henüz radyo favorin yok") : L("İstasyon bulunamadı"))
                        .foregroundStyle(.secondary)
                }
                ForEach(stations) { station in
                    HStack(spacing: 7) {
                        Button { radio.play(station) } label: {
                            Label(station.name, systemImage: radio.current?.id == station.id ? "speaker.wave.2.fill" : "play.fill")
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .help(station.name)
                        let saved = radio.favorites.contains { $0.id == station.id }
                        Button { radio.toggleFavorite(station) } label: {
                            Image(systemName: saved ? "star.fill" : "star")
                        }
                        .accessibilityLabel(saved ? L("Favoriden çıkar") : L("Favoriye ekle"))
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func load() {
        request?.cancel()
        loading = true
        failed = false
        let region = country
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        request = Task {
            do {
                let stations = try await RadioDirectory.load(country: region, query: search)
                guard !Task.isCancelled else { return }
                results = stations
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
            loading = false
        }
    }
}

struct RadioPlayback: View {
    @ObservedObject var radio: Radio
    let station: RadioStation

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: "radio")
                Text(station.name).fontWeight(.semibold).lineLimit(1).help(station.name)
                Spacer()
                if !radio.playing { ProgressView().controlSize(.mini) }
                Button { radio.stop() } label: { Image(systemName: "stop.fill") }
                    .buttonStyle(.plain)
                    .help(L("Radyoyu durdur"))
                    .accessibilityLabel(L("Radyoyu durdur"))
            }
            Slider(value: $radio.volume, in: 0...1) { Text(L("Radyo sesi")) }
                .labelsHidden()
                .controlSize(.small)
        }
    }
}

