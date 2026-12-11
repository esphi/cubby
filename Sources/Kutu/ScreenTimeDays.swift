import Foundation

enum ScreenTimeDays {
    static func split(from start: Date, to end: Date, calendar: Calendar) -> [(Date, TimeInterval)] {
        var parts: [(Date, TimeInterval)] = []
        var cursor = start
        while cursor < end {
            let day = calendar.startOfDay(for: cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let boundary = min(end, calendar.startOfDay(for: next))
            guard boundary > cursor else { break }
            parts.append((day, boundary.timeIntervalSince(cursor)))
            cursor = boundary
        }
        return parts
    }
}
