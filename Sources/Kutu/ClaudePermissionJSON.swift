import Foundation

enum ClaudePermissionJSON {
    static func object(_ data: Data) -> [String: Any]? {
        guard String(data: data, encoding: .utf8) != nil,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              unambiguous(data) else { return nil }
        return object
    }

    // Foundation sonda kalan virgülü ve yinelenen anahtarları da kabul eder.
    // Bunları değiştirip yeniden yazmak veya kartta göstermek başka bir anlam üretebilir.
    private static func unambiguous(_ data: Data) -> Bool {
        let bytes = Array(data)
        var scopes: [Set<String>?] = []
        var i = 0
        var previous: UInt8 = 0
        while i < bytes.count {
            let byte = bytes[i]
            i += 1
            switch byte {
            case 9, 10, 13, 32: continue
            case 123: scopes.append([])
            case 91: scopes.append(nil)
            case 125, 93:
                guard previous != 44, !scopes.isEmpty else { return false }
                scopes.removeLast()
            case 34:
                let start = i - 1
                while i < bytes.count, bytes[i] != 34 {
                    i += bytes[i] == 92 ? 2 : 1
                }
                guard i < bytes.count else { return false }
                i += 1
                var next = i
                while next < bytes.count, [9, 10, 13, 32].contains(bytes[next]) { next += 1 }
                if next < bytes.count, bytes[next] == 58 {
                    guard let scope = scopes.indices.last,
                          let key = (try? JSONSerialization.jsonObject(with: Data(bytes[start..<i]), options: .fragmentsAllowed)) as? String,
                          scopes[scope]?.insert(key).inserted == true else { return false }
                }
            default: break
            }
            previous = byte
        }
        return scopes.isEmpty
    }
}
