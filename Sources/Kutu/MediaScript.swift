import Foundation

/// AppleScript, uygulamanın ana iş parçacığına girmeden ayrı süreçte çalışır.
enum MediaScript {
    private static let queue = DispatchQueue(label: "Cubby.muzik-komut", qos: .utility)

    static func run(_ source: String) async -> String? {
        await execute(source, raw: false) { $0 }
    }

    static func artwork(from source: String) async -> Data? {
        await execute(source, raw: true, decode: artwork)
    }

    private static func execute<Value>(_ source: String, raw: Bool, decode: @escaping (String) -> Value?) async -> Value? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = (raw ? ["-s", "s"] : []) + ["-e", source]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return await TimedProcess.run(process, on: queue, timeout: 3) {
            decode(String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .newlines))
        }
    }

    /// osascript kaynak biçiminde dört karakterlik tür kodundan sonra onaltılık baytları döndürür.
    static func artwork(_ value: String) -> Data? {
        guard value.hasPrefix("«data "), value.hasSuffix("»") else { return nil }
        let hex = value.dropFirst(10).dropLast().utf8
        guard !hex.isEmpty, hex.count.isMultiple(of: 2) else { return nil }
        var bytes = Data(capacity: hex.count / 2)
        var cursor = hex.makeIterator()
        while let first = cursor.next(), let second = cursor.next() {
            guard let a = digit(first), let b = digit(second) else { return nil }
            bytes.append(a * 16 + b)
        }
        return bytes
    }

    private static func digit(_ value: UInt8) -> UInt8? {
        switch value {
        case 48...57: value - 48
        case 65...70: value - 55
        case 97...102: value - 87
        default: nil
        }
    }
}
