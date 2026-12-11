import SwiftUI

enum WorldClocks {
    static let limit = 6

    static func city(_ identifier: String) -> String {
        (identifier.split(separator: "/").last.map(String.init) ?? identifier).replacingOccurrences(of: "_", with: " ")
    }

    static func zones(_ identifiers: [String]) -> [TimeZone] {
        var seen = Set<String>()
        return Array(identifiers.compactMap { id in
            seen.insert(id).inserted ? TimeZone(identifier: id) : nil
        }.prefix(limit))
    }

    static func difference(_ zone: TimeZone, local: TimeZone, at date: Date) -> String {
        let minutes = (zone.secondsFromGMT(for: date) - local.secondsFromGMT(for: date)) / 60
        if minutes == 0 { return L("Yerel saatle aynı") }
        let sign = minutes > 0 ? "+" : "−"
        let hours = abs(minutes) / 60
        let remainder = abs(minutes) % 60
        return remainder == 0 ? "\(sign)\(hours)" : String(format: "%@%d:%02d", sign, hours, remainder)
    }
}

struct WorldClocksRow: View {
    let identifiers: [String]

    var body: some View {
        let zones = WorldClocks.zones(identifiers)
        if !zones.isEmpty {
            TimelineView(.everyMinute) { context in
                HStack(spacing: 10) {
                    Image(systemName: "globe").foregroundStyle(Tone.accent)
                        .accessibilityLabel(L("Dünya saati"))
                    ForEach(zones, id: \.identifier) { zone in
                        HStack(spacing: 4) {
                            Text(WorldClocks.city(zone.identifier)).lineLimit(1)
                            Text(time(context.date, zone: zone)).monospacedDigit()
                            Text(WorldClocks.difference(zone, local: .autoupdatingCurrent, at: context.date))
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help(zone.identifier.replacingOccurrences(of: "_", with: " "))
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func time(_ date: Date, zone: TimeZone) -> String {
        var format = Date.FormatStyle.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        format.locale = Locale(identifier: Lang.isEnglish ? "en_GB" : "tr_TR")
        format.timeZone = zone
        return format.format(date)
    }
}

struct WorldClockButton: View {
    @ObservedObject var store: Store
    @State private var presented = false

    var body: some View {
        CircleButton(icon: "globe", help: L("Dünya saati")) { presented.toggle() }
            .popover(isPresented: $presented) {
                ScrollView {
                    WorldClockPicker(store: store)
                        .textFieldStyle(CubbyField())
                        .padding(12)
                }
                .frame(width: 260, height: 250)
            }
    }
}

struct WorldClockPicker: View {
    @ObservedObject var store: Store
    @State private var search = ""

    var body: some View {
        let chosen = WorldClocks.zones(store.settings.dunyaSaatSehirleri).map(\.identifier)
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = query.isEmpty ? [] : TimeZone.knownTimeZoneIdentifiers.filter {
            !chosen.contains($0) && $0.replacingOccurrences(of: "_", with: " ").localizedStandardContains(query)
        }
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(chosen, id: \.self) { identifier in
                HStack {
                    Text(zoneLabel(identifier))
                    Spacer()
                    Button {
                        store.settings.dunyaSaatSehirleri = chosen.filter { $0 != identifier }
                    } label: {
                        Label(L("Kaldır"), systemImage: "minus.circle").labelStyle(.iconOnly)
                    }
                    .help(L("Kaldır"))
                }
            }
            if chosen.count < WorldClocks.limit {
                TextField(L("Saat dilimlerinde şehir ara"), text: $search)
                ForEach(found.prefix(12), id: \.self) { identifier in
                    Button {
                        store.settings.dunyaSaatSehirleri = chosen + [identifier]
                        search = ""
                    } label: {
                        Label(zoneLabel(identifier), systemImage: "plus.circle")
                    }
                }
                if !query.isEmpty && found.isEmpty { Text(L("Şehir bulunamadı")).foregroundStyle(.secondary) }
            } else {
                Text(L("En fazla 6 şehir")).foregroundStyle(.secondary)
            }
        }
    }

    private func zoneLabel(_ identifier: String) -> String {
        let region = identifier.split(separator: "/").dropLast().joined(separator: " / ").replacingOccurrences(of: "_", with: " ")
        return region.isEmpty ? WorldClocks.city(identifier) : "\(WorldClocks.city(identifier)) · \(region)"
    }
}
