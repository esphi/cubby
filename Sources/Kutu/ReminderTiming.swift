import Foundation

struct ReminderTiming: Equatable {
    enum Occasion { case birthday, anniversary }

    enum Status: Equatable {
        case today(hour: Int? = nil, minute: Int = 0)
        case overdue(days: Int)
        case upcoming(days: Int)
        case undated, old, hidden

        var order: Int {
            switch self {
            case .today: 0
            case .overdue: 1
            case .upcoming: 2
            case .undated: 3
            case .old: 4
            case .hidden: 5
            }
        }
    }

    let status: Status
    let date: Date?
    var occasion: Occasion? = nil
    var annualYear: Int? = nil

    static func evaluate(due: Date?, hasTime: Bool, title: String, repeatsYearly: Bool,
                         now: Date, timeZone: TimeZone = .current) -> Self {
        let name = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
        let birthday = ["dogum gunu", "birthday"].contains { name.contains($0) }
        let annual = repeatsYearly || birthday || ["yil donumu", "yildonumu", "anniversary"].contains { name.contains($0) }
        guard let due else { return Self(status: annual ? .hidden : .undated, date: nil) }

        // Yerel yıl/ay/günü UTC gece yarısına taşı; yaz saati geçişleri gün farkını etkilemesin.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let today = calendar.startOfDay(for: now)
        func dayNumber(_ date: Date) -> Int {
            let civilDate = calendar.dateComponents([.era, .year, .month, .day], from: date)
            return utc.ordinality(of: .day, in: .era, for: utc.date(from: civilDate)!)!
        }
        let todayNumber = dayNumber(today)

        if annual {
            let month = calendar.component(.month, from: due)
            let day = calendar.component(.day, from: due)
            var year = calendar.component(.year, from: today)
            func occurrence(in year: Int) -> Date {
                let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
                // 29 Şubat, artık yıl değilse ayın son gününe çekilir.
                let lastDay = calendar.range(of: .day, in: .month, for: first)!.count
                return calendar.date(from: DateComponents(year: year, month: month, day: min(day, lastDay)))!
            }
            var date = occurrence(in: year)
            if date < today {
                year += 1
                date = occurrence(in: year)
            }
            let days = dayNumber(date) - todayNumber
            let status: Status = days == 0 ? .today() : (days <= 7 ? .upcoming(days: days) : .hidden)
            return Self(status: status, date: date, occasion: birthday ? .birthday : .anniversary, annualYear: year)
        }

        let days = dayNumber(due) - todayNumber
        let status: Status
        switch days {
        case ..<(-7): status = .old
        case -7 ..< 0: status = .overdue(days: -days)
        case 0 where hasTime && due < now: status = .overdue(days: 0)
        case 0 where hasTime:
            status = .today(hour: calendar.component(.hour, from: due), minute: calendar.component(.minute, from: due))
        case 0: status = .today()
        case 1...7: status = .upcoming(days: days)
        default: status = .hidden
        }
        return Self(status: status, date: due)
    }

    func precedes(_ other: Self) -> Bool {
        if status.order != other.status.order { return status.order < other.status.order }
        guard let date, let otherDate = other.date else { return false }
        switch status {
        case .overdue, .old: return date > otherDate
        default: return date < otherDate
        }
    }
}
