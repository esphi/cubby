import Foundation

/// Steam'in metin biçimi: anahtar/değer çiftleri, iç içe bloklar, tırnak ve satır yorumu.
indirect enum ValveKeyValues: Equatable {
    case text(String)
    case object([String: Self])

    subscript(_ key: String) -> Self? { fields?[key.lowercased()] }

    var fields: [String: Self]? {
        if case let .object(fields) = self { return fields }
        return nil
    }

    var text: String? {
        if case let .text(text) = self { return text }
        return nil
    }

    static func parse(_ source: String) throws -> Self {
        var parser = Parser(source: source.unicodeScalars[...])
        return try parser.object(depth: 0)
    }

    private enum Token: Equatable { case word(String), open, close, end }
    enum ParseError: Error { case invalid }

    private struct Parser {
        var source: String.UnicodeScalarView.SubSequence

        mutating func token() throws -> Token {
            while let first = source.first {
                if first == "\u{FEFF}" || CharacterSet.whitespacesAndNewlines.contains(first) {
                    source.removeFirst()
                } else if source.starts(with: "//".unicodeScalars) {
                    source = source.drop(while: { $0 != "\n" && $0 != "\r" })
                } else { break }
            }
            guard let first = source.popFirst() else { return .end }
            if first == "{" { return .open }
            if first == "}" { return .close }
            var word = String.UnicodeScalarView()
            if first == "\"" {
                while let next = source.popFirst() {
                    if next == "\"" { return .word(String(word)) }
                    // Yalnız kaçırılmış tırnak ve ters eğik çizgiyi çöz.
                    if next == "\\", let escaped = source.first, escaped == "\"" || escaped == "\\" {
                        word.append(source.removeFirst())
                    } else {
                        word.append(next)
                    }
                }
                throw ParseError.invalid
            }
            word.append(first)
            while let next = source.first,
                  next != "{", next != "}", next != "\"", !CharacterSet.whitespacesAndNewlines.contains(next) {
                word.append(source.removeFirst())
            }
            return .word(String(word))
        }

        mutating func object(depth: Int) throws -> ValveKeyValues {
            guard depth <= 32 else { throw ParseError.invalid }
            var values: [String: ValveKeyValues] = [:]
            while true {
                switch try token() {
                case .end where depth == 0, .close where depth > 0: return .object(values)
                case let .word(key):
                    switch try token() {
                    case let .word(value): values[key.lowercased()] = .text(value)
                    case .open: values[key.lowercased()] = try object(depth: depth + 1)
                    default: throw ParseError.invalid
                    }
                default: throw ParseError.invalid
                }
            }
        }
    }
}

struct SteamManifest: Equatable {
    let name: String
    let downloadTotal: UInt64
    let downloaded: UInt64
    let stageTotal: UInt64
    let staged: UInt64
    let flags: UInt64

    init?(source: String) {
        guard let root = try? ValveKeyValues.parse(source)["appstate"],
              let name = root["name"]?.text, !name.isEmpty,
              let rawFlags = root["stateflags"]?.text, let flags = UInt64(rawFlags) else { return nil }
        func bytes(_ key: String) -> UInt64 { root[key]?.text.flatMap(UInt64.init) ?? 0 }
        self.name = name
        self.flags = flags
        downloadTotal = bytes("bytestodownload")
        downloaded = min(bytes("bytesdownloaded"), downloadTotal)
        stageTotal = bytes("bytestostage")
        staged = min(bytes("bytesstaged"), stageTotal)
    }

    private var updating: Bool {
        flags & (0x100 | 0x400 | 0x10000 | 0x20000 | 0x40000 | 0x80000 | 0x100000 | 0x200000 | 0x400000) != 0
    }

    var paused: Bool { flags & 0x200 != 0 }
    var inProgress: Bool { updating || paused }
    var ready: Bool {
        flags & 4 != 0 && flags & (1 | 2 | 32 | 128 | 2048) == 0 && !inProgress
    }

    var fraction: Double {
        let total = Double(downloadTotal) + Double(stageTotal)
        return total > 0 ? (Double(downloaded) + Double(staged)) / total : 0
    }

    static func libraryRoots(source: String) throws -> [URL] {
        let root = try ValveKeyValues.parse(source)
        guard let entries = root["libraryfolders"]?.fields else { throw ValveKeyValues.ParseError.invalid }
        return entries.compactMap { key, entry in
            guard UInt64(key) != nil, let path = entry["path"]?.text ?? entry.text, path.hasPrefix("/") else { return nil }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
    }
}

struct SteamDownloadRate {
    private struct Sample {
        let time: TimeInterval
        let downloaded: UInt64
        let work: Double
    }

    private var samples: [Sample] = []
    private var previous: SteamManifest?

    mutating func record(_ manifest: SteamManifest, at time: TimeInterval) {
        if manifest.paused || samples.last.map({ time - $0.time > 30 }) == true || previous.map({
            $0.paused || $0.downloadTotal != manifest.downloadTotal || $0.stageTotal != manifest.stageTotal
                || $0.downloaded > manifest.downloaded || $0.staged > manifest.staged
        }) == true {
            samples.removeAll()
        }
        previous = manifest
        guard !manifest.paused else { return }
        if samples.last?.time == time { samples.removeLast() }
        samples.append(Sample(time: time, downloaded: manifest.downloaded,
                              work: Double(manifest.downloaded) + Double(manifest.staged)))
        let cutoff = time - 30
        if let index = samples.lastIndex(where: { $0.time <= cutoff }), index > 0 {
            samples.removeFirst(index)
        }
    }

    func estimate() -> (speed: Double?, remaining: TimeInterval?) {
        guard let manifest = previous, let first = samples.first, let last = samples.last,
              last.time - first.time >= 2 else { return (nil, nil) }
        let start = max(first.time, last.time - 30)
        let next = samples.dropFirst().first ?? last
        let blend = (start - first.time) / (next.time - first.time)
        let seconds = last.time - start
        let speed = (Double(last.downloaded - first.downloaded) - Double(next.downloaded - first.downloaded) * blend) / seconds
        let workRate = (last.work - first.work - (next.work - first.work) * blend) / seconds
        let remaining = Double(manifest.downloadTotal - manifest.downloaded) + Double(manifest.stageTotal - manifest.staged)
        return (speed > 0 ? speed : nil, workRate > 0 && remaining > 0 ? remaining / workRate : nil)
    }
}
