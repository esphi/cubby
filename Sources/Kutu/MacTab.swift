import AppKit
import SwiftUI

/// Mac sekmesi: pil, uyanık tut, diskler (harici dahil), ses çıkışı, temizlik.
struct MacTab: View {
    @ObservedObject var c: NotchController

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                BatteryCard(power: c.power)
                AwakeCard(awake: c.awake)
            }
            .frame(width: 232)
            VStack(spacing: 10) {
                DisksCard(volumes: c.volumes)
                OutputCard(audio: c.audio, privacy: c.privacy)
            }
            CleanCard(cleaner: c.cleaner)
                .frame(width: 262)
        }
    }
}

private struct BatteryCard: View {
    @ObservedObject var power: Power
    @State private var health = BatteryHealth.read()
    @State private var minutes: Int? = BatteryHealth.minutesRemaining()

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    CardTitle(text: L("Pil"), icon: power.pluggedIn ? "battery.100percent.bolt" : "battery.75percent")
                    Spacer()
                }
                if power.hasBattery {
                    Text(pct(power.percent))
                        .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(power.low ? Color(hex: "#FF8A80") : .white)
                    Text(stateText)
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    if let h = health.healthPercent {
                        Text(L("Sağlık %@", pct(h)) + (health.cycles.map { " · " + L("%ld döngü", $0) } ?? ""))
                            .font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                    }
                } else {
                    Text(L("Bu Mac pilsiz")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                }
                Spacer(minLength: 0)
            }
        }
        .onAppear { minutes = BatteryHealth.minutesRemaining(); health = BatteryHealth.read() }
        .onChange(of: power.percent) { _, _ in minutes = BatteryHealth.minutesRemaining() }
    }

    private var stateText: String {
        if power.pluggedIn { return power.charging ? L("Şarj oluyor") : L("Prizde, dolu") }
        if let m = minutes { return m >= 60 ? L("Yaklaşık %ld sa %ld dk kaldı", m / 60, m % 60) : L("Yaklaşık %ld dk kaldı", m) }
        return L("Pilde")
    }
}

private struct AwakeCard: View {
    @ObservedObject var awake: KeepAwake

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    CardTitle(text: L("Uyanık tut"), icon: awake.active ? "cup.and.saucer.fill" : "cup.and.saucer")
                    Spacer()
                    if awake.active {
                        Button(L("Kapat")) { awake.stop() }
                            .buttonStyle(.plain).font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: "#7CC4FF"))
                    }
                }
                Text(awake.active ? L("Ekran kararmayacak · %@", awake.remainingText) : L("İndirme, sunum ya da uzun bir iş için Mac uyumasın."))
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    chip(L("30 dk")) { awake.start(minutes: 30) }
                    chip(L("1 sa")) { awake.start(minutes: 60) }
                    chip(L("2 sa")) { awake.start(minutes: 120) }
                    chip(L("Süresiz")) { awake.start(minutes: nil) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func chip(_ t: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(t).font(.system(size: 11, weight: .semibold, design: .rounded)).fixedSize()
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }
}

private struct DisksCard: View {
    @ObservedObject var volumes: Volumes

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                CardTitle(text: L("Diskler"), icon: "internaldrive")
                ScrollView {
                    VStack(spacing: 9) {
                        ForEach(volumes.list) { v in row(v) }
                    }
                }
                .scrollIndicators(.never)
                if let m = volumes.message {
                    Text(m).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
            }
        }
        .onAppear { volumes.reload() }
    }

    private func row(_ v: Volumes.Volume) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: v.internalDisk ? "laptopcomputer" : "externaldrive.fill")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                Text(v.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 4)
                Text(L("%@ boş", byteText(v.free))).font(.system(size: 10.5, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
                if v.ejectable {
                    Button { volumes.eject(v) } label: {
                        Image(systemName: "eject.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .help(L("Güvenle çıkar"))
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(Double(v.free) / Double(max(v.total, 1)) < 0.1 ? Color(hex: "#FF8A80") : Color.white.opacity(0.8))
                        .frame(width: g.size.width * CGFloat(Double(v.used) / Double(max(v.total, 1))))
                }
            }
            .frame(height: 4)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { volumes.open(v) }
        .help(L("Çift tıkla: Finder'da aç · toplam %@", byteText(v.total)))
    }
}

private struct OutputCard: View {
    @ObservedObject var audio: AudioOutputs
    @ObservedObject var privacy: PrivacyWatch

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CardTitle(text: L("Ses çıkışı"), icon: "speaker.wave.2.fill")
                    Spacer(minLength: 6)
                    LabeledChip(icon: privacy.micMuted ? "mic.slash.fill" : "mic.fill",
                                title: privacy.muteTitle, active: privacy.micMuted, help: "⌃⌥M") {
                        privacy.toggleMute()
                    }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(audio.devices) { d in
                            let on = d.id == audio.current
                            Button { audio.select(d) } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: d.icon).font(.system(size: 11, weight: .semibold))
                                    Text(d.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                                }
                                .foregroundStyle(on ? Color.black : .white.opacity(0.85))
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.never)
                if privacy.muteFailed {
                    Text(L("Bu mikrofon susturulamıyor"))
                        .font(.system(size: 11)).foregroundStyle(Color(hex: "#FF8A80"))
                }
            }
        }
        .frame(height: privacy.muteFailed ? 94 : 74)
    }
}

/// Temizlik: tara → türlere göre toplam → seçip Çöp'e taşı.
private struct CleanCard: View {
    @ObservedObject var cleaner: Cleaner
    @State private var confirm = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    CardTitle(text: L("Yer aç"), icon: "sparkles")
                    Spacer()
                    if !cleaner.scanning, cleaner.scannedOnce {
                        Button(L("Yeniden tara")) { cleaner.scan() }
                            .buttonStyle(.plain).font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: "#7CC4FF"))
                    }
                }
                if cleaner.scanning {
                    Spacer()
                    HStack { ProgressView().controlSize(.small); Text(cleaner.status).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)) }
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else if cleaner.results.isEmpty {
                    Spacer()
                    Text(cleaner.scannedOnce ? (cleaner.freed > 0 ? L("%@ Çöp'e taşındı. Çöp'ü boşaltınca yer açılır.", byteText(cleaner.freed)) : L("Temizlenecek bir şey yok.")) : L("Büyük dosyaları, eski indirilenleri ve önbellekleri bulurum. Sen seçmeden hiçbir şeye dokunmam, sildiklerim Çöp'e gider."))
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    if !cleaner.scannedOnce {
                        Button { cleaner.scan() } label: {
                            Text(L("Tara")).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.black)
                                .padding(.horizontal, 18).padding(.vertical, 7).background(Capsule().fill(Color.white))
                        }
                        .buttonStyle(.plain).frame(maxWidth: .infinity)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Cleaner.Kind.allCases, id: \.self) { kind in
                                let list = cleaner.results.filter { $0.kind == kind }
                                if !list.isEmpty {
                                    Text("\(L(kind.rawValue)) · \(byteText(cleaner.total(kind)))")
                                        .font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                                    ForEach(list) { f in row(f) }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    Button {
                        if confirm { cleaner.trashSelected(); confirm = false }
                        else {
                            confirm = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { confirm = false }
                        }
                    } label: {
                        Text(confirm ? L("Emin misin? %@ Çöp'e", byteText(cleaner.selectedSize)) : L("Seçilenleri Çöp'e taşı · %@", byteText(cleaner.selectedSize)))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.black).frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(Capsule().fill(confirm ? Color(hex: "#FFB86B") : Color.white))
                    }
                    .buttonStyle(.plain)
                    .disabled(cleaner.selected.isEmpty)
                    .opacity(cleaner.selected.isEmpty ? 0.4 : 1)
                }
            }
        }
    }

    private func row(_ f: Cleaner.Found) -> some View {
        let on = cleaner.selected.contains(f.id)
        return HStack(spacing: 6) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 12)).foregroundStyle(on ? Color(hex: "#7CC4FF") : .white.opacity(0.4))
            Text(f.url.lastPathComponent).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            Text(byteText(f.size)).font(.system(size: 10.5, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
        }
        .contentShape(Rectangle())
        .onTapGesture { if on { cleaner.selected.remove(f.id) } else { cleaner.selected.insert(f.id) } }
        .contextMenu { Button(L("Finder'da göster")) { cleaner.reveal(f) } }
        .help(f.url.path)
    }
}
