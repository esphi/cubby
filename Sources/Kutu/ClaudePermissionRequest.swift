import Foundation

enum ClaudePermissionDecision: UInt8 {
    case allow = 65
    case deny = 68

    var output: Data {
        switch self {
        case .allow:
            return Data(#"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#.utf8)
        case .deny:
            return Data(#"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"Kullanıcı çentikten reddetti"}}}"#.utf8)
        }
    }
}

struct ClaudePermissionRequest: Identifiable {
    let id = UUID()
    let cwd: String
    let tool: String
    let description: String?
    let detail: String
    let question: Bool

    init?(_ data: Data) {
        guard !data.isEmpty, data.count <= ClaudePermissionWire.limit,
              let root = ClaudePermissionJSON.object(data),
              root["hook_event_name"] as? String == "PermissionRequest",
              let cwd = root["cwd"] as? String, !cwd.isEmpty,
              let tool = root["tool_name"] as? String, !tool.isEmpty,
              let input = root["tool_input"] as? [String: Any]
        else { return nil }

        self.cwd = Self.visible(cwd, lineBreaks: false)
        self.tool = Self.visible(tool, lineBreaks: false)
        description = (input["description"] as? String).map { Self.visible($0, lineBreaks: false) }
        question = tool == "AskUserQuestion" || tool == "ExitPlanMode"
        if question {
            detail = ""
            return
        }

        var remaining = input
        if description != nil { remaining.removeValue(forKey: "description") }
        var parts: [String] = []
        switch tool {
        case "Bash":
            guard let command = remaining.removeValue(forKey: "command") as? String, !command.isEmpty else { return nil }
            parts.append(Self.visible(command))
        case "Edit", "Write", "Read":
            guard let path = remaining.removeValue(forKey: "file_path") as? String, !path.isEmpty else { return nil }
            parts.append(Self.visible(path))
            if tool == "Edit" {
                guard let old = remaining.removeValue(forKey: "old_string") as? String,
                      let new = remaining.removeValue(forKey: "new_string") as? String else { return nil }
                parts += [L("Çıkan metin") + "\n" + Self.visible(old), L("Eklenen metin") + "\n" + Self.visible(new)]
            } else if tool == "Write" {
                guard let content = remaining.removeValue(forKey: "content") as? String else { return nil }
                parts.append(L("Eklenen metin") + "\n" + Self.visible(content))
            }
        default:
            remaining = input
        }

        if !remaining.isEmpty || parts.isEmpty {
            guard let string = try? Self.displayJSON(remaining) else { return nil }
            parts.append(string)
        }
        detail = parts.joined(separator: "\n")
    }

    private static func displayJSON(_ value: Any, indent: String = "") throws -> String {
        let next = indent.count < 24 ? indent + "  " : indent
        let entries: [String]
        let brackets: (String, String)
        switch value {
        case let dictionary as [String: Any]:
            brackets = ("{", "}")
            entries = try dictionary.keys.sorted().compactMap { key in
                guard let value = dictionary[key] else { return nil }
                return try displayJSON(key) + ": " + displayJSON(value, indent: next)
            }
        case let list as [Any]:
            brackets = ("[", "]")
            entries = try list.map { try displayJSON($0, indent: next) }
        default:
            let safe = (value as? String).map { visible($0, lineBreaks: false) } ?? value
            let data = try JSONSerialization.data(withJSONObject: safe, options: [.fragmentsAllowed, .withoutEscapingSlashes])
            return String(decoding: data, as: UTF8.self)
        }
        if entries.isEmpty { return brackets.0 + brackets.1 }
        return brackets.0 + "\n" + next + entries.joined(separator: ",\n" + next) + "\n" + indent + brackets.1
    }

    static func visible(_ text: String, lineBreaks: Bool = true) -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            // Satır sonu ve sekme kodda olağan; okunur ama yine görünür işaretle.
            if lineBreaks, scalar == "\n" { result += " ↵\n"; continue }
            if lineBreaks, scalar == "\t" { result += "⇥   "; continue }
            if scalar.properties.isDefaultIgnorableCodePoint || scalar == "⟨" || scalar == "⟩"
                        || [.control, .format, .lineSeparator, .paragraphSeparator, .nonspacingMark, .enclosingMark].contains(scalar.properties.generalCategory) {
                result += String(format: "⟨U+%04X⟩", scalar.value)
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
