import AppKit
import SwiftUI

/// Yapay zekâ sekmesi: oturum listesi ve limitler ya da seçilen oturumun canlı kaydı.
struct UsageTab: View {
    @ObservedObject var c: NotchController
    @State private var selected: AgentWatch.Session?

    var body: some View {
        Group {
            if let selected, c.store.settings.kapaliAjan {
                AgentLiveView(agents: c.agents, session: selected) { self.selected = nil }
                    .id(selected.id)
            } else {
                HStack(spacing: 10) {
                    SessionsCard(agents: c.agents, store: c.store) { selected = $0 }
                    AICard(ai: c.ai).frame(width: 370)
                }
            }
        }
        .onAppear { if CommandLine.arguments.contains("--test-oturum") { selected = c.agents.sessions.first } }
        .onDisappear { selected = nil }
        .onChange(of: c.store.settings.kapaliAjan) { _, enabled in if !enabled { selected = nil } }
    }
}

private struct SessionsCard: View {
    @ObservedObject var agents: AgentWatch
    @ObservedObject var store: Store
    let select: (AgentWatch.Session) -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                CardTitle(text: L("Açık oturumlar"), icon: "terminal.fill")
                if !store.settings.kapaliAjan {
                    EmptyNote(icon: "terminal", title: L("Takip kapalı"), text: L("Açarsan Claude Code ve Codex işi bitirince ya da sana soru sorunca çentik haber verir."), button: L("Aç")) { store.settings.kapaliAjan = true }
                } else if agents.sessions.isEmpty {
                    EmptyNote(icon: "terminal", title: L("Şu an açık oturum yok"), text: L("Terminalde Claude Code ya da Codex'i başlat. İşi bitince çentikte yeşil tik çıkar."))
                } else {
                    TimelineView(.periodic(from: .now, by: 20)) { ctx in
                        ScrollView { VStack(spacing: 5) { ForEach(agents.sessions) { row($0, ctx.date) } } }.scrollIndicators(.never)
                    }
                }
            }
        }
    }

    private func row(_ s: AgentWatch.Session, _ now: Date) -> some View {
        Button { select(s) } label: {
            HStack(spacing: 10) {
                Circle().fill(s.status.color).frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Text([s.tool.rawValue, s.folder == "~" || s.folder == s.name ? "" : s.folder].filter { !$0.isEmpty }.joined(separator: " · ")).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 4)
                Text(s.label(now)).font(.system(size: 11.5, weight: .semibold).monospacedDigit()).foregroundStyle(s.status.color)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct AICard: View {
    @ObservedObject var ai: AIUsage

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    CardTitle(text: L("Limitler"), icon: "gauge.with.dots.needle.50percent")
                    Spacer()
                    LabeledChip(icon: "arrow.clockwise", title: L("Yenile")) { ai.refresh() }
                }
                // Modele özel haftalık limit varsa satır artar; kart taşmasın, kaysın.
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        claudeBlock
                        Divider().overlay(Color.white.opacity(0.08))
                        codexBlock
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .onAppear { ai.setActive(true) }
        .onDisappear { ai.setActive(false) }
    }

    @ViewBuilder private var claudeBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Claude")).font(.system(size: 12.5, weight: .bold, design: .rounded))
            if !ai.claudeLimits.isEmpty {
                ForEach(ai.claudeLimits) { l in
                    meter(l.name == "session" ? L("5 saatlik") : (l.name == "all models" ? L("Haftalık") : L("Haftalık") + " · " + l.name), l.window)
                }
            } else if ai.claudeAsked == nil {
                Text(L("Claude'a soruluyor…")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
            } else if let c = ai.claude {
                Text(L("Yüzde alınamadı: terminalde claude yazıp giriş yaptığından emin ol. Bu Mac'teki kullanımın:"))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                stat(L("5 saat"), L("%ld yanıt", c.messages5h), c.session.resetsAt)
                stat(L("7 gün"), L("%ld yanıt", c.messagesWeek), nil)
            } else {
                Text(L("Son bir haftada Claude Code kaydı yok.")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    @ViewBuilder private var codexBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Codex")).font(.system(size: 12.5, weight: .bold, design: .rounded))
            if let x = ai.codex {
                meter(L("5 saatlik"), x.session)
                meter(L("Haftalık"), x.week)
            } else {
                Text(ai.lastRefresh == nil ? L("Kayıtlar okunuyor…") : L("Codex kaydı bulunamadı.")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    /// Kalan yüzde: çubuk boşaldıkça limit biter.
    private func meter(_ title: String, _ w: AIUsage.Window) -> some View {
        let left = max(0, 100 - Int(w.percent ?? 0))
        let tint = left <= 10 ? Color(hex: "#FF8A80") : (left <= 35 ? Color(hex: "#FFB86B") : Color(hex: "#7EE0A1"))
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(w.percent == nil ? "—" : L("%@ kaldı", pct(left))).font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(tint)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(tint).frame(width: g.size.width * CGFloat(left) / 100)
                }
            }
            .frame(height: 6)
            if let r = w.resetsAt, r > Date() {
                Text(L("Yenilenme: %@", resetText(r))).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private func stat(_ title: String, _ value: String, _ reset: Date?) -> some View {
        HStack {
            Text(title).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            Spacer()
            Text(value).font(.system(size: 11, weight: .semibold).monospacedDigit())
            if let r = reset, r > Date() {
                Text("· \(resetText(r))").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private func resetText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = trLocale
        f.setLocalizedDateFormatFromTemplate("EEEEHHmm")
        guard Calendar.current.isDateInToday(d) else { return f.string(from: d) }
        return clock(d) + " (" + L("%@ sonra", AgentWatch.Session.duration(d.timeIntervalSinceNow)) + ")"
    }
}

extension AgentWatch.Status {
    var color: Color {
        switch self {
        case .working: Color(hex: "#FFB86B")
        case .waiting: Color(hex: "#7CC4FF")
        case .idle: Color(hex: "#7EE0A1")
        }
    }
}

extension AgentWatch.Session {
    func label(_ now: Date) -> String {
        switch status {
        case .working: L("%@ çalışıyor", Self.duration(now.timeIntervalSince(since)))
        case .waiting: L("seni bekliyor")
        case .idle: L("hazır")
        }
    }

    static func duration(_ s: TimeInterval) -> String {
        s < 60 ? L("%ld sn", max(0, Int(s))) : (s < 3600 ? L("%ld dk", Int(s / 60)) : L("%ld sa %ld dk", Int(s / 3600), Int(s / 60) % 60))
    }
}

struct ScreenTimeCard: View {
    @ObservedObject var st: ScreenTime

    var body: some View {
        Card {
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                let list = st.today()
                let total = list.reduce(0) { $0 + $1.seconds }
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        CardTitle(text: L("Ekran süresi"), icon: "hourglass.bottomhalf.filled")
                        Text(ScreenTime.duration(total))
                            .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                        Text(L("bugün, başındayken")).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
                        Spacer(minLength: 4)
                        weekChart
                    }
                    .frame(width: 150, alignment: .leading)
                    VStack(alignment: .leading, spacing: 7) {
                        if list.isEmpty {
                            Text(L("Uygulama kullandıkça burada birikir. Veriler Mac'inde kalır."))
                                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        }
                        ForEach(Array(list.prefix(6)), id: \.id) { item in
                            appRow(item.id, item.seconds, max: list.first?.seconds ?? 1)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func appRow(_ id: String, _ secs: Double, max: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if let i = st.icon(id) { Image(nsImage: i).resizable().frame(width: 15, height: 15) }
                Text(st.name(id)).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 4)
                Text(ScreenTime.duration(secs)).font(.system(size: 10.5, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
            }
            GeometryReader { g in
                Capsule().fill(Color(hex: "#7CC4FF").opacity(0.8))
                    .frame(width: max > 0 ? g.size.width * CGFloat(secs / max) : 0)
            }
            .frame(height: 3)
        }
    }

    private var weekChart: some View {
        let vals = (0..<7).reversed().map { st.total(daysAgo: $0) }
        let top = max(vals.max() ?? 1, 1)
        let f = DateFormatter()
        f.locale = trLocale
        f.dateFormat = "EEEEE"
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(vals.enumerated()), id: \.offset) { i, v in
                VStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i == 6 ? Color(hex: "#7CC4FF") : Color.white.opacity(0.3))
                        .frame(width: 12, height: max(2, 46 * CGFloat(v / top)))
                    Text(f.string(from: Calendar.current.date(byAdding: .day, value: i - 6, to: Date())!))
                        .font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                }
                .help(ScreenTime.duration(v))
            }
        }
        .frame(height: 62, alignment: .bottom)
    }
}
