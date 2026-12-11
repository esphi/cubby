import Foundation

enum CaptureKind: String, CaseIterable, Sendable {
    case reminder = "animsatici", event = "etkinlik", timer = "sayac", alarm, annual = "yillik", note = "not"
}

enum CaptureRepeat: String, Sendable {
    case daily, weekly, monthly, yearly
}

struct CaptureDraft: Equatable, Sendable {
    var kind: CaptureKind
    var title: String
    var date: Date?
    var hasTime = false
    var duration: TimeInterval?
    var location: String?
    var person: String?
    var recurrence: CaptureRepeat?
    var confident = true

    var needsDate: Bool {
        kind == .event || kind == .alarm || kind == .annual || kind == .timer || (kind == .reminder && recurrence != nil)
    }

    var canSave: Bool { !title.isEmpty && (!needsDate || date != nil) }
}

enum CaptureRules {
    private struct Match {
        let values: [String]
        var text: String { values[0] }
        subscript(_ index: Int) -> String { values[index] }
    }

    private static func match(_ pattern: String, in text: String) -> Match? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return Match(values: (0..<found.numberOfRanges).map {
            Range(found.range(at: $0), in: text).map { String(text[$0]) } ?? ""
        })
    }

    private static let weekdays = [
        ["pazar", "sunday"], ["pazartesi", "monday"], ["salı", "tuesday"], ["çarşamba", "wednesday"],
        ["perşembe", "thursday"], ["cuma", "friday"], ["cumartesi", "saturday"]
    ]
    private static let months = [
        ["ocak", "january"], ["şubat", "february"], ["mart", "march"], ["nisan", "april"],
        ["mayıs", "may"], ["haziran", "june"], ["temmuz", "july"], ["ağustos", "august"],
        ["eylül", "september"], ["ekim", "october"], ["kasım", "november"], ["aralık", "december"]
    ]

    private static let edge = #"(?<![\p{L}\d])"#
    private static let end = #"(?![\p{L}\d])"#
    private static let quantity = #"([1-9]\d{0,3})\s*(saniye|seconds?|secs?|sn|dakika|minutes?|mins?|dk|saat|hours?|hrs?)"#
    private static let clock = #"([01]?\d|2[0-3])(?:[:.]([0-5]\d))?"#

    private static func seconds(_ amount: String, _ unit: String) -> TimeInterval? {
        guard let number = Double(amount) else { return nil }
        let unit = unit.lowercased()
        if ["saniye", "sn", "second", "seconds", "sec", "secs"].contains(unit) { return number }
        if ["saat", "hour", "hours", "hr", "hrs"].contains(unit) { return number * 3600 }
        return number * 60
    }

    static func parse(_ input: String, now: Date = .now, calendar: Calendar = .current) -> CaptureDraft {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = match(#"^\s*(?:not(?: al| et)?|note(?: down)?|write down)(?:\s*:\s*|\s+|$)"#, in: text)
        if let note {
            return CaptureDraft(kind: .note, title: clean(String(text.dropFirst(note.text.count))))
        }

        let timing = timing(in: text, now: now, calendar: calendar)
        let quantity = match(edge + #"(?:for\s+)?"# + quantity + end, in: text)
        let duration = quantity.flatMap { seconds($0[1], $0[2]) }
        let timerWords = match(#"\b(?:sayaç|say|timer|countdown|count down|set a timer)\b"#, in: text)
        let alarmWords = match(#"\b(?:uyandır(?: beni)?|alarm(?: kur)?|wake(?: me)? up)\b"#, in: text)
        let annualWords = match(#"\b(?:doğum günü|yıl ?dönümü|birthday|anniversary)\b"#, in: text)
        let repetition = repeatMatch(in: text)
        let reminderWords = match(#"\b(?:hatırlat(?:ıcı)?|anımsat(?:ıcı)?|remind(?: me)?(?: to)?|reminder)\b"#, in: text)
        let eventWords = match(#"\b(?:etkinlik|event)\s*:?\s*"#, in: text)
        let appointment = match(#"\b(?:toplantı|randevu|dişçi|doktor|buluşma|görüşme|sunum|ders|meeting|appointment|dentist|doctor|lunch|dinner|presentation|class)\b"#, in: text)
        let action = match(#"\b(?:öde|ara|gönder|al|yap|bitir|teslim et|unutma|pay|call|send|buy|finish|submit|pick up)\b"#, in: text)
        let kind: CaptureKind
        if alarmWords != nil { kind = .alarm }
        else if timerWords != nil || (duration != nil && timing.relative && repetition == nil && reminderWords == nil && eventWords == nil && appointment == nil) { kind = .timer }
        else if annualWords != nil && eventWords == nil { kind = .annual }
        else if reminderWords != nil { kind = .reminder }
        else if eventWords != nil || (timing.date != nil && (timing.duration != nil || appointment != nil)) { kind = .event }
        else if timing.date != nil || action != nil { kind = .reminder }
        else if appointment != nil { kind = .event }
        else { kind = .note }

        let place = kind == .event ? match(#"(?:^|[,;]\s*|\s)(?:yer\s*:|konum\s*:|location\s*:|at\s+(?!\d))\s*([^,;]+)"#, in: text)
            ?? match(#"(?:[,;]\s*|\s)([\p{L}]+)['’](?:da|de|ta|te)\b"#, in: text) : nil
        let person = kind == .event ? match(#"(?:,\s*|\s+)(?:([\p{L}]+)['’](?:le|la)|(?:with|kişi\s*:)\s+([^,;]+))"#, in: text) : nil
        var title = text
        if kind != .note {
            let explicitDuration = kind == .timer || kind == .event ? quantity?.text : nil
            let parts = timing.parts + [place?.text, person?.text, repetition?.text, timerWords?.text,
                                        alarmWords?.text, reminderWords?.text, eventWords?.text, explicitDuration].compactMap { $0 }
            for part in parts.sorted(by: { $0.count > $1.count }) {
                if let range = title.range(of: part) { title.replaceSubrange(range, with: " ") }
            }
            title = clean(title.replacingOccurrences(of: #"(?i)^(?:(?:set|for|to|için|bir)\b[\s,:-]*)+|\s+\b(?:on|at)\s*$"#, with: "", options: .regularExpression))
        }
        return CaptureDraft(kind: kind, title: title,
                            date: kind == .timer ? duration.map { now.addingTimeInterval($0) } : timing.date,
                            hasTime: timing.hasTime || kind == .timer,
                            duration: kind == .timer ? duration : kind == .event ? timing.duration ?? duration : nil,
                            location: place?[1].trimmingCharacters(in: .whitespaces),
                            person: person.map { clean($0[1].isEmpty ? $0[2] : $0[1]) },
                            recurrence: kind == .annual ? .yearly : recurrence(repetition?.text),
                            confident: kind == .timer && duration != nil || kind == .reminder && (reminderWords != nil || timing.date != nil && action != nil)
                                || kind != .note && kind != .reminder && timing.date != nil)
    }

    static func clean(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:–-")))
    }

    private static func repeatMatch(in text: String) -> Match? {
        let namedDays = weekdays.flatMap { $0 }.joined(separator: "|")
        return match(#"\b(?:her gün|her hafta|her ay|her yıl|every day|every week|every month|every year|daily|weekly|monthly|yearly|annually|(?:her|every)\s+(?:"#
                     + namedDays + #"))\b"#, in: text)
    }

    static func recurrence(_ text: String?) -> CaptureRepeat? {
        guard let repetition = text.flatMap(repeatMatch)?.text.lowercased() else { return nil }
        switch repetition {
        case "her gün", "every day", "daily": return .daily
        case "her hafta", "every week", "weekly": return .weekly
        case "her ay", "every month", "monthly": return .monthly
        case "her yıl", "every year", "yearly", "annually": return .yearly
        default: return .weekly
        }
    }

    static func duration(in text: String) -> TimeInterval? {
        match(edge + quantity + end, in: text).flatMap { seconds($0[1], $0[2]) }
    }

    struct Timing {
        var date: Date?
        var hasTime = false
        var duration: TimeInterval?
        var relative = false
        var parts: [String] = []
    }

    static func timing(in text: String, now: Date, calendar: Calendar) -> Timing {
        if let relative = match(edge + #"(?:(?:in)\s+)?"# + quantity + end + #"(?:\s+(sonra|later))?"#, in: text),
           relative.text.lowercased().hasPrefix("in ") || !relative[3].isEmpty,
           let duration = seconds(relative[1], relative[2]) {
            return Timing(date: now.addingTimeInterval(duration), hasTime: true, relative: true, parts: [relative.text])
        }

        let monthNames = months.flatMap { $0 }.joined(separator: "|")
        let weekdayNames = weekdays.reversed().flatMap { $0 }.joined(separator: "|")
        let day = match(edge + #"(?:([0-3]?\d)\s+("# + monthNames + #")|("# + monthNames + #")\s+([0-3]?\d)(?:st|nd|rd|th)?)(?:\s*,?\s+(\d{4}))?"# + end, in: text)
        let weekday = match(edge + #"(?:(next|gelecek|haftaya|önümüzdeki)\s+)?("# + weekdayNames + ")" + end, in: text)
        let relativeDay = match(edge + #"(bugün|yarın|öbür gün|today|tomorrow|the day after tomorrow)"# + end, in: text)
        let dayPart = match(edge + #"(öğleden sonra|sabah|akşam|gece|öğlen|morning|afternoon|evening|tonight|noon)"# + end, in: text)

        let datePart = day ?? relativeDay ?? weekday
        var clockText = text
        if let part = datePart?.text, let range = clockText.range(of: part) {
            clockText.replaceSubrange(range, with: " ")
        }
        let range = match(edge + #"(?:saat\s+|at\s+)?"# + clock + #"\s*(am|pm)?\s*[-–—]\s*"# + clock + #"(?:\s*(am|pm))?"# + end, in: clockText)
        let marked = match(edge + #"(?:(?:saat|at)\s+"# + clock + #"(?:\s*(am|pm))?|"# + clock + #"(\s*(?:am|pm)|['’](?:da|de|ta|te)))"# + end, in: clockText)
        let precise = match(edge + #"([01]?\d|2[0-3])[:.]([0-5]\d)"# + end, in: clockText)
        let afterDay = [relativeDay, weekday, day, dayPart].compactMap { $0?.text }.compactMap { phrase -> Match? in
            guard let r = text.range(of: phrase) else { return nil }
            return match(#"^\s+"# + clock + end + #"(?!\s*(?:dk|dakika|saniye|min|hour|saat|minutes?)\b)"#, in: String(text[r.upperBound...]))
        }.first

        var start: (hour: Int, minute: Int)?
        let clockPart = range ?? marked ?? precise ?? afterDay
        if let range {
            var firstMeridiem = range[3].isEmpty ? range[6] : range[3]
            if range[3].isEmpty, !range[6].isEmpty, let first = Int(range[1]), let last = Int(range[4]),
               first % 12 > last % 12, (1...12).contains(first), (1...12).contains(last) {
                firstMeridiem = range[6].lowercased() == "pm" ? "am" : "pm"
            }
            start = time(range[1], range[2], firstMeridiem)
        } else if let marked {
            start = marked[1].isEmpty ? time(marked[4], marked[5], marked[6]) : time(marked[1], marked[2], marked[3])
        } else if let simple = precise ?? afterDay {
            start = time(simple[1], simple[2], "")
        }
        if let dayPart {
            switch dayPart[1].lowercased(with: Locale(identifier: "tr_TR")) {
            case "sabah", "morning": if start == nil { start = (9, 0) }
            case "öğleden sonra", "afternoon": start = evening(start, defaultHour: 15)
            case "akşam", "evening": start = evening(start, defaultHour: 19)
            case "gece", "tonight": start = evening(start, defaultHour: 22)
            default: if start == nil { start = (12, 0) }
            }
        }
        let parts = [datePart?.text, dayPart?.text, clockPart?.text].compactMap { $0 }
        guard datePart != nil || start != nil else { return Timing() }

        let today = calendar.startOfDay(for: now)
        var target = today
        if let day {
            let name = day[2].isEmpty ? day[3] : day[2]
            let number = day[1].isEmpty ? day[4] : day[1]
            guard let month = months.firstIndex(where: { row in row.contains { $0.compare(name, options: .caseInsensitive) == .orderedSame } }),
                  let number = Int(number),
                  let date = civilDate(day: number, month: month + 1, year: Int(day[5]), today: today, calendar: calendar) else {
                return Timing(parts: parts)
            }
            target = date
        } else if let relativeDay {
            let days = ["yarın": 1, "tomorrow": 1, "öbür gün": 2, "the day after tomorrow": 2]
            target = calendar.date(byAdding: .day, value: days[relativeDay[1].lowercased(with: Locale(identifier: "tr_TR"))] ?? 0, to: today) ?? today
        } else if let weekday, let index = weekdays.firstIndex(where: { row in row.contains { $0.compare(weekday[2], options: .caseInsensitive) == .orderedSame } }) {
            let offset = (index + 1 - calendar.component(.weekday, from: today) + 7) % 7
            target = calendar.date(byAdding: .day, value: offset + (weekday[1].isEmpty ? 0 : 7), to: today) ?? today
        }
        var date = start.flatMap { calendar.date(bySettingHour: $0.hour, minute: $0.minute, second: 0, of: target) } ?? target
        if day == nil, start != nil, date <= now {
            date = calendar.date(byAdding: .day, value: weekday == nil ? 1 : 7, to: date) ?? date
        }
        let duration: TimeInterval?
        if let range, let start, let finish = time(range[4], range[5], range[6]) {
            let endHour = dayPart != nil && start.hour >= 12 && finish.hour < 12 && range[6].isEmpty ? finish.hour + 12 : finish.hour
            let minutes = (endHour * 60 + finish.minute - start.hour * 60 - start.minute + 1440) % 1440
            duration = minutes > 0 ? TimeInterval(minutes * 60) : nil
        } else {
            duration = nil
        }
        return Timing(date: date, hasTime: start != nil, duration: duration, parts: parts)
    }

    private static func time(_ hour: String, _ minute: String, _ suffix: String) -> (hour: Int, minute: Int)? {
        guard var h = Int(hour) else { return nil }
        let suffix = suffix.trimmingCharacters(in: .whitespaces).lowercased()
        if suffix == "am" || suffix == "pm" {
            guard (1...12).contains(h) else { return nil }
            h = h % 12 + (suffix == "pm" ? 12 : 0)
        }
        return (h, Int(minute) ?? 0)
    }

    private static func evening(_ time: (hour: Int, minute: Int)?, defaultHour: Int) -> (hour: Int, minute: Int) {
        guard let time else { return (defaultHour, 0) }
        return (time.hour < 12 ? time.hour + 12 : time.hour, time.minute)
    }

    private static func civilDate(day: Int, month: Int, year: Int?, today: Date, calendar: Calendar) -> Date? {
        let current = calendar.component(.year, from: today)
        for candidate in year.map({ [$0] }) ?? Array(current...current + 8) {
            let components = DateComponents(year: candidate, month: month, day: day)
            if let date = calendar.date(from: components), calendar.component(.day, from: date) == day, date >= today { return date }
        }
        return nil
    }
}
