import Foundation
import Testing
@testable import Kutu

@Test(arguments: [(10, 25, 25.0), (3, 29, 23.0)])
func screenTimeSplitsBerlinClockChanges(month: Int, day: Int, hours: Double) throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
    let start = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
    let next = try #require(calendar.date(byAdding: .day, value: 1, to: start))
    let parts = ScreenTimeDays.split(from: start.addingTimeInterval(-60), to: next.addingTimeInterval(120), calendar: calendar)
    #expect(parts.map { $0.1 } == [60, hours * 3600, 120])
    #expect(parts.map { calendar.component(.day, from: $0.0) } == [day - 1, day, day + 1])
}
