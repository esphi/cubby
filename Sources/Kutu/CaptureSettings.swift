import EventKit
import SwiftUI

struct CaptureSettings: View {
    @ObservedObject var store: Store
    @ObservedObject var agenda: Agenda

    var body: some View {
        SettingsPage {
            SettingsSection(L("Cubby’ye söyle")) {
                Toggle(L("Cubby’ye söyle"), isOn: $store.settings.cubbyyeSoyle)
                Toggle(L("Kapalı çentikte sayacı göster"), isOn: $store.settings.kapaliSayac)
                if store.settings.cubbyyeSoyle {
                    destination(.event, title: L("Etkinlikler nereye eklensin"), selection: $store.settings.yakalamaTakvimi)
                    destination(.reminder, title: L("Anımsatıcılar nereye eklensin"), selection: $store.settings.yakalamaAnimsaticiListesi)
                    if agenda.calendarAllowed && !agenda.captureHasGoogle {
                        Text(L("Google takvimini kullanmak için hesabını İnternet Hesapları’na ekle ve Takvim’i aç."))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                        Button(L("İnternet Hesapları’nı aç")) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
            SettingsSection(L("Dünya saati")) {
                Toggle(L("Dünya saatini Ajanda’da göster"), isOn: $store.settings.dunyaSaati)
                if store.settings.dunyaSaati { WorldClockPicker(store: store) }
            }
        }
    }

    @ViewBuilder private func destination(_ entity: EKEntityType, title: String, selection: Binding<String>) -> some View {
        if entity == .event ? agenda.calendarAllowed : agenda.remindersAllowed {
            let destinations = agenda.captureDestinations(entity).filter(\.writable)
                .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
            let visible = Binding(get: { destinations.contains { $0.id == selection.wrappedValue } ? selection.wrappedValue : "" },
                                  set: { selection.wrappedValue = $0 })
            Picker(title, selection: visible) {
                Text(L("Sistem varsayılanı")).tag("")
                ForEach(destinations) { Text($0.label).tag($0.id) }
            }
        } else {
            Button(entity == .event ? L("Takvime izin ver") : L("Anımsatıcılara izin ver")) {
                let status = EKEventStore.authorizationStatus(for: entity)
                if status == .denied || status == .restricted {
                    openCaptureSettings(entity == .event ? "Privacy_Calendars" : "Privacy_Reminders")
                } else if entity == .event {
                    agenda.connectCalendar()
                } else {
                    agenda.connectReminders()
                }
            }
        }
    }
}
