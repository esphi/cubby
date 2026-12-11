import Foundation
import Testing
@testable import Kutu

struct ReminderTimingTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func timing(_ due: Date?, now: Date, title: String = "İş", timed: Bool = false, yearly: Bool = false) -> ReminderTiming {
        ReminderTiming.evaluate(due: due, hasTime: timed, title: title, repeatsYearly: yearly, now: now, timeZone: calendar.timeZone)
    }

    @Test func lastYearsBirthday() {
        let due = date(2025, 12, 10, 8)
        let title = "Annemin DOĞUM GÜNÜ"
        #expect(timing(due, now: date(2026, 12, 2), title: title).status == .hidden)
        #expect(timing(due, now: date(2026, 12, 3), title: title).status == .upcoming(days: 7))
        #expect(timing(due, now: date(2026, 12, 9, 23), title: title).status == .upcoming(days: 1))
        let today = timing(due, now: date(2026, 12, 10, 22), title: title, timed: true)
        #expect(today.status == .today())
        #expect(today.occasion == .birthday)
        #expect(today.annualYear == 2026)
        let passed = timing(due, now: date(2026, 12, 11), title: title)
        #expect(passed.status == .hidden)
        #expect(passed.date == date(2027, 12, 10))
    }

    @Test(arguments: ["dogum gunu", "BIRTHDAY", "Dóğum Günü", "Doğum Günü"])
    func birthdayTitles(_ title: String) {
        #expect(timing(date(2025, 5, 1), now: date(2026, 5, 1), title: title).occasion == .birthday)
    }

    @Test(arguments: ["YIL DÖNÜMÜ", "Yıldönümü", "ANNIVERSARY"])
    func anniversaryTitles(_ title: String) {
        #expect(timing(date(2025, 5, 1), now: date(2026, 5, 1), title: title).occasion == .anniversary)
    }

    @Test func newYearAndLeapDay() {
        let next = timing(date(2025, 1, 2), now: date(2026, 12, 28, 23), yearly: true)
        #expect(next.status == .upcoming(days: 5))
        #expect(next.date == date(2027, 1, 2))
        #expect(next.annualYear == 2027)
        #expect(next.occasion == .anniversary)
        let leapDay = date(2024, 2, 29)
        #expect(timing(leapDay, now: date(2027, 2, 28), yearly: true).status == .today())
        #expect(timing(leapDay, now: date(2027, 3, 1), yearly: true).date == date(2028, 2, 29))
        #expect(timing(leapDay, now: date(2028, 2, 28), yearly: true).status == .upcoming(days: 1))
    }

    @Test func ordinaryTasksAndOrder() {
        let now = date(2026, 12, 10, 14, 59)
        let today = timing(date(2026, 12, 10), now: now)
        let timed = timing(date(2026, 12, 10, 15), now: now, timed: true)
        let late = timing(date(2026, 12, 10, 14), now: now, timed: true)
        let twoDaysLate = timing(date(2026, 12, 8), now: now)
        let threeDaysAway = timing(date(2026, 12, 13), now: now)
        let sevenDaysAway = timing(date(2026, 12, 17), now: now)
        let old = timing(date(2026, 11, 30), now: now)
        let undated = timing(nil, now: now)
        #expect(today.status == .today())
        #expect(timed.status == .today(hour: 15))
        #expect(late.status == .overdue(days: 0))
        #expect(twoDaysLate.status == .overdue(days: 2))
        #expect(timing(date(2026, 12, 3), now: now).status == .overdue(days: 7))
        #expect(timing(date(2026, 12, 2), now: now).status == .old)
        #expect(old.status == .old)
        #expect(threeDaysAway.status == .upcoming(days: 3))
        #expect(sevenDaysAway.status == .upcoming(days: 7))
        #expect(timing(date(2026, 12, 18), now: now).status == .hidden)
        #expect(undated.status == .undated)
        let mixed = [old, undated, sevenDaysAway, twoDaysLate, timed, threeDaysAway, late, today]
        #expect(mixed.sorted { $0.precedes($1) } == [today, timed, late, twoDaysLate, threeDaysAway, sevenDaysAway, undated, old])
    }

    @Test func cubbyBirthdayOutfit() {
        #expect(CubbyLook.choose(.init(mood: .music, birthday: true)).items == [.parti, .pasta])
        #expect(CubbyLook.choose(.init(feast: .national, birthday: true)).items == [.bayrak])
        #expect(CubbyLook.choose(.init(dressUp: false, fixed: [.bere], birthday: true)).items == [.bere])
    }

    @Test func midnightClockChange() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 9, day: 6))!
        let due = calendar.date(from: DateComponents(year: 2026, month: 9, day: 7))!
        let result = ReminderTiming.evaluate(due: due, hasTime: false, title: "İş", repeatsYearly: false,
                                             now: now, timeZone: calendar.timeZone)
        #expect(result.status == .upcoming(days: 1))
    }
}
