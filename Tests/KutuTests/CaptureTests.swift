import Foundation
import Testing
@testable import Kutu

private let captureCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
    return calendar
}()
private let captureNow = captureCalendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 16))!

@Test(arguments: [
    ("cuma faturayı öde", CaptureKind.reminder), ("yarın annemi ara", .reminder),
    ("bugün raporu gönder", .reminder), ("her ay faturayı öde", .reminder),
    ("kahve almayı hatırlat", .reminder), ("25 dakika sonra hatırlat: fırını kontrol et", .reminder),
    ("salı 14-15 dişçi, Ahmet'le", .event), ("yarın 14:00 toplantı 45 dk, yer: ofis", .event),
    ("etkinlik cuma öğleden sonra, sunum", .event), ("pazartesi sabah doktor randevusu", .event),
    ("10 dk sonra çayı kapat", .timer), ("25 dakika say", .timer),
    ("sayaç 30 saniye", .timer), ("2 saat sonra hamuru kontrol et", .timer),
    ("yarın 7'de uyandır", .alarm), ("cuma 07.30 alarm kur", .alarm), ("sabah uyandır beni", .alarm),
    ("annemin doğum günü 4 mart", .annual), ("yıl dönümü 25 aralık", .annual),
    ("not al: kitap için üç fikir", .note), ("not: salı 14.00", .note), ("Mutfak için üç fikir", .note),
    ("pay the bill Friday", .reminder), ("send the report tomorrow", .reminder),
    ("call Mum tonight", .reminder), ("remind me to stretch in 10 minutes", .reminder),
    ("Friday 2-3 pm dentist with Alex", .event), ("meeting tomorrow at 3 pm for 20 minutes, location: HQ", .event),
    ("book club event tomorrow evening", .event), ("doctor appointment on Monday morning", .event),
    ("set a timer for 25 minutes", .timer), ("in 10 minutes take the tea off", .timer), ("count down 30 seconds", .timer),
    ("wake me up tomorrow at 7 am", .alarm), ("alarm at 6:30", .alarm), ("wake up at 8 pm", .alarm),
    ("Mum's birthday March 4", .annual), ("anniversary December 25", .annual),
    ("note: Friday at 3 pm", .note), ("write down the project idea", .note), ("A thought about the kitchen", .note),
])
func captureRecognizesIntent(input: String, expected: CaptureKind) {
    #expect(CaptureRules.parse(input, now: captureNow, calendar: captureCalendar).kind == expected)
}

@Test func captureExtractsEventDetails() throws {
    let event = CaptureRules.parse("salı 14-15 dişçi, Ahmet’le, yer: klinik", now: captureNow, calendar: captureCalendar)
    #expect(event.title == "dişçi")
    #expect(event.duration == 3600)
    #expect(event.person == "Ahmet")
    #expect(event.location == "klinik")
    let date = try #require(event.date)
    #expect(captureCalendar.component(.day, from: date) == 15)
    #expect(captureCalendar.component(.hour, from: date) == 14)
}

@Test(arguments: [("sabah", 9), ("öğleden sonra", 15), ("akşam", 19), ("gece", 22)])
func captureUsesDaypartHour(daypart: String, hour: Int) throws {
    let draft = CaptureRules.parse("yarın \(daypart) raporu gönder", now: captureNow, calendar: captureCalendar)
    let date = try #require(draft.date)
    #expect(captureCalendar.component(.hour, from: date) == hour)
    #expect(captureCalendar.component(.day, from: date) == 11)
}

@Test func captureMovesPastTimeToTomorrow() throws {
    for text in ["saat 7'de uyandır", "bugün saat 8:15 fatura öde", "pay the bill at 7 am"] {
        let draft = CaptureRules.parse(text, now: captureNow, calendar: captureCalendar)
        let date = try #require(draft.date)
        #expect(captureCalendar.component(.day, from: date) == 11)
        #expect(draft.hasTime)
    }
}

@Test func captureUsesYearlyRecurrence() throws {
    let annual = CaptureRules.parse("annemin doğum günü 4 mart", now: captureNow, calendar: captureCalendar)
    #expect(annual.recurrence == .yearly)
    let date = try #require(annual.date)
    #expect(captureCalendar.component(.year, from: date) == 2027)
    #expect(captureCalendar.component(.month, from: date) == 3)
    #expect(captureCalendar.component(.day, from: date) == 4)
}

@Test func captureUsesRepeatAndClockRange() throws {
    let reminder = CaptureRules.parse("her cuma faturayı öde", now: captureNow, calendar: captureCalendar)
    #expect(reminder.kind == .reminder)
    #expect(reminder.recurrence == .weekly)
    #expect(reminder.title == "faturayı öde")
    let event = CaptureRules.parse("Friday 11-1 pm lunch with Sam", now: captureNow, calendar: captureCalendar)
    let date = try #require(event.date)
    #expect(captureCalendar.component(.hour, from: date) == 11)
    #expect(event.duration == 7200)
    #expect(event.title == "lunch")
}

@Test func captureUndoIsLatestOnlyAndExpires() throws {
    var undo = CaptureUndo()
    var records = ["eski", "yeni"]
    let old = undo.record(now: captureNow) { records.removeAll { $0 == "eski" } }
    let latest = undo.record(now: captureNow) { records.removeAll { $0 == "yeni" } }
    #expect(try !undo.undo(old, now: captureNow))
    #expect(try !undo.undo(latest, now: captureNow.addingTimeInterval(6)))
    #expect(records == ["eski", "yeni"])
    #expect(try undo.undo(latest, now: captureNow.addingTimeInterval(5)))
    #expect(try !undo.undo(latest, now: captureNow.addingTimeInterval(5)))
    #expect(records == ["eski"])
}

@Test func captureSelectsWritableCalendarAndFallsBack() {
    let destinations = [
        CaptureDestination(id: "google", account: "Google", title: "Kişisel", writable: true),
        CaptureDestination(id: "icloud", account: "iCloud", title: "Ev", writable: true),
        CaptureDestination(id: "readonly", account: "Google", title: "Tatiller", writable: false)
    ]
    #expect(destinations[0].label == "Google · Kişisel")
    #expect(CaptureDestination.resolve(selected: "google", systemDefault: "icloud", in: destinations) == "google")
    for selected in ["", "missing", "readonly"] {
        #expect(CaptureDestination.resolve(selected: selected, systemDefault: "icloud", in: destinations) == "icloud")
    }
    #expect(CaptureDestination.resolve(selected: "", systemDefault: "readonly", in: destinations) == nil)
}

@Test func worldClocksLimitAndOffset() throws {
    let zones = WorldClocks.zones(["bad", "Europe/Istanbul", "Asia/Kolkata", "Asia/Tokyo", "Europe/London",
                                 "Europe/Istanbul", "Europe/Paris", "Asia/Dubai", "America/Toronto"])
    #expect(zones.count == 6)
    let kolkata = try #require(zones.first { $0.identifier == "Asia/Kolkata" })
    #expect(WorldClocks.difference(kolkata, local: captureCalendar.timeZone, at: captureNow) == "+2:30")
}
