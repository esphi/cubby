import AppKit
import Combine
import SwiftUI

struct OnboardingCoach: View {
    let stage: OnboardingFlow.Stage
    @ObservedObject var store: Store
    let agenda: Agenda
    let location: Location
    let focus: Focus
    let send: (OnboardingFlow.Event) -> Void

    private let ink = Color(hex: "#D8DBFF")
    private let green = Color(hex: "#88E6AB")

    var body: some View {
        Group {
            if case let .coaching(step, confirmed) = stage {
                card(step, confirmed: confirmed)
                    .frame(width: 420)
            } else {
                Button(L("Tanıtımı kapat")) { send(.close) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.65), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.16)))
            }
        }
        .fixedSize(horizontal: true, vertical: true)
        .environment(\.colorScheme, .dark)
        .padding(1)
    }

    private func card(_ step: OnboardingFlow.Step, confirmed: Bool) -> some View {
        let copy = copy(for: step)
        let shape = RoundedRectangle(cornerRadius: 18)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(copy.title)
                        .font(.system(size: 19, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(copy.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.73))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { send(.close) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(.white.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Tanıtımı kapat"))
                .help(L("Tanıtımı kapat"))
            }
            content(for: step, confirmed: confirmed)
            Divider().overlay(.white.opacity(0.06))
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    ForEach(OnboardingFlow.Step.allCases, id: \.rawValue) { item in
                        Capsule()
                            .fill(item == step ? ink : .white.opacity(item.rawValue < step.rawValue ? 0.38 : 0.18))
                            .frame(width: item == step ? 15 : 5, height: 5)
                    }
                }
                .accessibilityLabel(L("%ld / %ld adım", step.rawValue, OnboardingFlow.Step.allCases.count))

                Spacer()
                if confirmed {
                    Label(L("Tamamlandı"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(green)
                } else {
                    if step != .shortcuts {
                        Button(L(step == .activity ? "Geç" : step == .permissions ? "Devam" : "Atla")) { send(.skip) }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    if step == .language { action(L("Başlayalım"), .begin) }
                    if step == .shortcuts { action(L("Hazırsın"), .ready) }
                }
            }
            .frame(height: 27)
        }
        .padding(18)
        .background {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(Color(hex: "#171724").opacity(0.84)))
        }
        .overlay(shape.strokeBorder(.white.opacity(0.13)))
    }

    @ViewBuilder
    private func content(for step: OnboardingFlow.Step, confirmed: Bool) -> some View {
        switch step {
        case .language:
            Picker(L("Dil"), selection: $store.settings.arayuzDili) {
                Text(L("Sistem")).tag("sistem")
                Text(L("Türkçe")).tag("tr")
                Text(L("English")).tag("en")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .disabled(confirmed)
        case .activity:
            VStack(alignment: .leading, spacing: 9) {
                activity("music.note", L("Müzik"), L("Çalan parça"))
                activity("terminal", L("Claude / Codex"), L("Çalışıyor ya da seni bekliyor"))
                activity("timer", L("Odak"), L("Kalan süre"))
                activity("sportscourt", L("Maç"), L("Canlı skor"))
                OnboardingFocusButton(focus: focus, confirmed: confirmed).padding(.top, 3)
            }
        case .permissions:
            OnboardingPermissions(agenda: agenda, location: location)
        case .shortcuts:
            VStack(spacing: 7) {
                shortcut(L("Pano geçmişini aç"), "⌃⌥V")
                shortcut(L("Cubby’ye söyle"), "⌃⌥N")
                shortcut(L("Ekrandan yazı al"), "⌃⌥S")
                shortcut(L("Metni başlat / duraklat"), "⌃⌥P")
                shortcut(L("Mikrofonu aç / kapat"), "⌃⌥M")
            }
        default:
            EmptyView()
        }
    }

    private func action(_ title: String, _ event: OnboardingFlow.Event) -> some View {
        Button(title) { send(event) }
            .font(.system(size: 12, weight: .semibold))
            .buttonStyle(.borderedProminent)
            .tint(ink)
            .foregroundStyle(Color(hex: "#19192A"))
            .keyboardShortcut(.defaultAction)
    }

    private func activity(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(ink)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(title).fontWeight(.medium)
            Spacer(minLength: 6)
            Text(detail).foregroundStyle(.white.opacity(0.7))
        }
        .font(.system(size: 12))
        .accessibilityElement(children: .combine)
    }

    private func shortcut(_ title: String, _ keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(ink)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
        }
        .font(.system(size: 12))
        .accessibilityElement(children: .combine)
    }

    private func copy(for step: OnboardingFlow.Step) -> (title: String, detail: String) {
        switch step {
        case .language: (L("Merhaba, ben Cubby."), L("Birlikte başlamadan önce arayüz dilini seç."))
        case .hover: (L("Fareyi çentiğe götür"), L("Ekranın üst ortasında bir an bekle, panel açılacak."))
        case .shelf: (L("Bir dosyayı çentiğe sürükle"), L("Panel açılınca dosyanı Raf alanına bırak."))
        case .clipboard: (L("Bir yazıyı ⌘C ile kopyala"), L("Herhangi bir uygulamadan yazı seç, kopyalayınca Pano’da gör."))
        case .activity: (L("Kapalı çentikte canlı bilgi"), L("Panel kapalıyken de çentiğe göz atabilirsin."))
        case .permissions: (L("İzinler"), L("Kullanmak istediğin özelliklere şimdi ya da sonra izin ver."))
        case .shortcuts: (L("Kısayollar"), L("Bu kısayolları hangi uygulamada olursan ol kullanabilirsin."))
        }
    }
}

private struct OnboardingFocusButton: View {
    let focus: Focus
    let confirmed: Bool
    @State private var running = false

    var body: some View {
        Button(L(running && !confirmed ? "Odak zaten açık" : "Dene: 25 dk odak başlat")) {
            guard !focus.running else { return }
            focus.start(minutes: 25)
        }
        .controlSize(.small)
        .disabled(running || confirmed)
        .onReceive(focus.$running.removeDuplicates()) { running = $0 }
    }
}

private struct OnboardingPermissions: View {
    @ObservedObject var agenda: Agenda
    @ObservedObject var location: Location
    @State private var screenAllowed = false

    var body: some View {
        VStack(spacing: 8) {
            row("calendar", L("Takvim"), allowed: agenda.calendarAllowed) { agenda.connectCalendar() }
            row("checklist", L("Anımsatıcılar"), allowed: agenda.remindersAllowed) { agenda.connectReminders() }
            row("location", L("Konum"), allowed: location.authorizationStatus == .authorizedAlways) {
                location.requestPermission()
            }
            row("viewfinder", L("Ekran Kaydı"), allowed: screenAllowed, detail: L("Ekrandan yazı al")) {
                screenAllowed = ScreenPick.requestPermission()
            }
        }
        .onAppear { refreshScreenPermission() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app == .current {
                refreshScreenPermission()
            }
        }
    }

    private func refreshScreenPermission() { screenAllowed = ScreenPick.hasPermission }

    private func row(_ icon: String, _ title: String, allowed: Bool, detail: String? = nil,
                     ask: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(Color(hex: "#D8DBFF"))
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                if let detail {
                    Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.67))
                }
            }
            Spacer(minLength: 4)
            if allowed {
                Label(L("İzin verildi"), systemImage: "checkmark")
                    .foregroundStyle(Color(hex: "#88E6AB"))
            } else {
                Text(L("İzin yok")).foregroundStyle(.white.opacity(0.63))
                Button(L("İzin ver")) {
                    NSApp.activate(ignoringOtherApps: true)
                    ask()
                }
                .controlSize(.small)
                .accessibilityLabel(L("%@ için izin ver", title))
            }
        }
        .font(.system(size: 12))
        .frame(minHeight: 23)
    }
}
