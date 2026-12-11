import Foundation

/// Yalnız bir tarama çalışır. Her dosya için okuma konumu ve sayımda kullanılan özet tutulur.
final class ClaudeUsageLogs: @unchecked Sendable {
    private struct Record {
        let date: Date
        let tokens: Int
        var reset: Date?
        var weeklyLimit = false
    }

    private struct Log {
        var identity: NSObject?
        var modified: Date?
        var offset = 0
        var partial = Data()
        var records: [Record] = []
    }

    private var files: [URL: Log] = [:]
    private let iso = ISO8601DateFormatter()

    init() {
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func read(in root: URL, now: Date = Date()) -> AIUsage.Claude? {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .fileResourceIdentifierKey, .contentModificationDateKey, .isRegularFileKey]
        guard let urls = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys)) else { return nil }
        let week = now.addingTimeInterval(-7 * 86400)
        let fiveHours = now.addingTimeInterval(-5 * 3600)
        var seen = Set<URL>()
        var usage = AIUsage.Claude()
        var first: Date?
        for case let url as URL in urls where url.pathExtension == "jsonl" {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let size = values.fileSize, let modified = values.contentModificationDate, modified > week else { continue }
            seen.insert(url)
            let identity = values.fileResourceIdentifier as? NSObject
            if files[url]?.identity != identity || (files[url]?.offset ?? 0) > size
                || (files[url]?.offset == size && files[url]?.modified != modified) {
                files[url] = nil
            }
            var log = files.removeValue(forKey: url) ?? Log(identity: identity)
            if log.offset < size { append(from: url, to: size, into: &log, week: week, now: now) }
            log.modified = modified
            log.records.removeAll { $0.reset.map { $0 <= now } ?? ($0.date <= week) }
            for record in log.records {
                if let reset = record.reset {
                    if reset > (usage.blockedUntil ?? .distantPast) {
                        usage.blockedUntil = reset
                        usage.blockedKind = record.weeklyLimit ? "hafta" : L("5 saat")
                    }
                    continue
                }
                usage.messagesWeek += 1
                if record.date > fiveHours {
                    usage.messages5h += 1
                    usage.tokens5h += record.tokens
                    first = min(first ?? record.date, record.date)
                }
            }
            files[url] = log
        }
        files = files.filter { seen.contains($0.key) }
        if let first {
            let hour = Calendar.current.dateInterval(of: .hour, for: first)?.start ?? first
            usage.session.resetsAt = hour.addingTimeInterval(5 * 3600)
        }
        return usage
    }

    private func append(from url: URL, to size: Int, into log: inout Log, week: Date, now: Date) {
        guard let file = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? file.close() }
        guard (try? file.seek(toOffset: UInt64(log.offset))) != nil else { return }
        while log.offset < size {
            guard let data = try? file.read(upToCount: min(256_000, size - log.offset)), !data.isEmpty else { break }
            log.offset += data.count
            log.partial.append(data)
            guard let last = log.partial.lastIndex(of: 10) else { continue }
            for bytes in log.partial[...last].split(separator: 10) {
                let line = String(decoding: bytes, as: UTF8.self)
                if let record = record(in: line, week: week, now: now) { log.records.append(record) }
            }
            log.partial = Data(log.partial.suffix(from: last + 1))
        }
    }

    private func record(in line: String, week: Date, now: Date) -> Record? {
        let limit = line.contains("\"rate_limit_info\"")
        guard limit || line.contains("\"type\":\"assistant\""),
              let stamp = line.range(of: "\"timestamp\":\""),
              let date = iso.date(from: String(line[stamp.upperBound...].prefix(24))) else { return nil }
        if limit, let range = line.range(of: "\"resetsAt\":"),
           let seconds = Double(line[range.upperBound...].prefix(while: \.isNumber)) {
            let reset = Date(timeIntervalSince1970: seconds)
            return reset > now ? Record(date: date, tokens: 0, reset: reset, weeklyLimit: line.contains("seven_day")) : nil
        }
        guard date > week else { return nil }
        let tokens = ["\"output_tokens\":", "\"input_tokens\":"].reduce(0) { sum, key in
            guard let range = line.range(of: key) else { return sum }
            return sum + (Int(line[range.upperBound...].prefix(while: \.isNumber)) ?? 0)
        }
        return Record(date: date, tokens: tokens)
    }
}
