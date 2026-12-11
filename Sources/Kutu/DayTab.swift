import SwiftUI

/// Paket kaynağı; geliştirme önizlemesinde `KUTU_KAYNAK` klasörüne düşer.
func resourceURL(_ name: String, _ ext: String, subdir: String? = nil) -> URL? {
    if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdir) { return u }
    if let dir = ProcessInfo.processInfo.environment["KUTU_KAYNAK"] {
        var u = URL(fileURLWithPath: dir)
        if let subdir { u.appendPathComponent(subdir) }
        u.appendPathComponent("\(name).\(ext)")
        if FileManager.default.fileExists(atPath: u.path) { return u }
        u = URL(fileURLWithPath: dir).appendingPathComponent("veri/\(name).\(ext)")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
    return nil
}

private let tr = Locale(identifier: "tr_TR")

struct CountdownCard: View {
    @ObservedObject var store: Store
    @State private var adding = false
    @State private var title = ""
    @State private var date = Date().addingTimeInterval(7 * 86400)

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CardTitle(text: L("Geri sayım"), icon: "hourglass")
                    Spacer()
                    Button { adding.toggle() } label: {
                        Image(systemName: adding ? "xmark" : "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
                if adding {
                    TextField(L("Ne? (Vize, doğum günü…)"), text: $title)
                        .textFieldStyle(.plain).font(.system(size: 12))
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.07)))
                    DatePicker("", selection: $date, displayedComponents: .date)
                        .labelsHidden().datePickerStyle(.field).font(.system(size: 11))
                    Button(L("Ekle")) {
                        let t = title.trimmingCharacters(in: .whitespaces)
                        guard !t.isEmpty else { return }
                        store.countdowns.append(Countdown(title: t, date: date))
                        title = ""
                        adding = false
                    }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .bold)).foregroundStyle(Color(hex: "#7CC4FF"))
                } else if let first = store.upcomingCountdowns.first {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(first.daysLeft == 0 ? L("Bugün") : "\(first.daysLeft)")
                            .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(first.daysLeft <= 3 ? Color(hex: "#FFB86B") : .white)
                        if first.daysLeft > 0 { Text(L("gün")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.5)) }
                    }
                    Text(first.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        .contextMenu { Button(L("Sil")) { store.countdowns.removeAll { $0.id == first.id } } }
                    Spacer(minLength: 0)
                    ForEach(store.upcomingCountdowns.dropFirst().prefix(2)) { cd in
                        HStack {
                            Text(cd.title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                            Spacer()
                            Text(L("%ld gün", cd.daysLeft)).font(.system(size: 10.5, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
                        }
                        .contextMenu { Button(L("Sil")) { store.countdowns.removeAll { $0.id == cd.id } } }
                    }
                } else {
                    Spacer()
                    Text(L("Sınav, doğum günü, teslim… + ile ekle, kaç gün kaldığını say."))
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
            }
        }
    }
}

enum DayText {
    static func money(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = tr
        f.numberStyle = .decimal
        f.maximumFractionDigits = v > 1000 ? 0 : 2
        f.minimumFractionDigits = v > 1000 ? 0 : 2
        return "₺" + (f.string(from: NSNumber(value: v)) ?? "")
    }

    static func status(_ m: Matches.Match) -> String {
        switch m.state {
        case "in": return m.clock.isEmpty ? L("Canlı") : "\(L("Canlı")) · \(m.clock)"
        case "post": return L("Bitti")
        default:
            let f = DateFormatter()
            f.locale = trLocale
            let cal = Calendar.current
            if cal.isDateInToday(m.date) { return L("Bugün") + " " + clock(m.date) }
            if cal.isDateInTomorrow(m.date) { return L("Yarın ") + clock(m.date) }
            f.dateFormat = "d MMM EEE HH:mm"
            return f.string(from: m.date)
        }
    }
}

struct DailyCard: View {
    @ObservedObject var daily: Daily
    @State private var showWord = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button { showWord.toggle() } label: {
                        CardTitle(text: showWord ? L("Günün kelimesi") : L("Günün şiiri"), icon: showWord ? "character.book.closed" : "text.quote")
                    }
                    .buttonStyle(.plain)
                    .help(L("Şiir / kelime"))
                    Spacer()
                    Button { showWord ? daily.anotherWord() : daily.anotherPoem() } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
                if showWord, let w = daily.word {
                    Text(w.word).font(.system(size: 16, weight: .bold, design: .rounded))
                    Text("\(w.kind) · \(w.meaning)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                    Text(w.example).font(.system(size: 10.5).italic()).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
                } else if let p = daily.poem {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(p.lines.prefix(4).enumerated()), id: \.offset) { _, l in
                            Text(l).font(.system(size: 11, design: .serif).italic()).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                        }
                    }
                    Text("— \(p.author)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
            }
        }
    }
}
