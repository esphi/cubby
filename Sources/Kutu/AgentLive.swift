import AppKit
import SwiftUI

/// Tam satırlar bayt olarak ayrılır; bölünmüş UTF-8 karakterleri sonraki yazmayı bekler.
struct AgentLogLines {
    private var pending = Data()
    var skipFirst: Bool

    init(skipFirst: Bool = false) { self.skipFirst = skipFirst }

    mutating func append(_ data: Data, line: (Data) -> Void) {
        var searchStart = pending.endIndex
        pending.append(data)
        var start = pending.startIndex
        while let end = pending[searchStart...].firstIndex(of: 10) {
            if skipFirst { skipFirst = false }
            else if end > start { line(Data(pending[start..<end])) }
            start = pending.index(after: end)
            searchStart = start
        }
        if skipFirst { pending.removeAll() }
        else if start != pending.startIndex { pending = Data(pending[start...]) }
    }
}

struct AgentStep: Identifiable, Equatable {
    enum Kind: Equatable {
        case command, read, edit, commentary, search, image, other(String)

        var title: String {
            switch self {
            case .command: L("Komut çalıştırdı")
            case .read: L("Dosya okudu")
            case .edit: L("Dosyayı değiştirdi")
            case .commentary: L("Ara açıklama")
            case .search: L("İnternette aradı")
            case .image: L("Resim çizdi")
            case let .other(name): name
            }
        }

        var icon: String {
            switch self {
            case .command: "terminal"
            case .read: "doc.text"
            case .edit: "pencil"
            case .commentary: "text.bubble"
            case .search: "magnifyingglass"
            case .image: "photo"
            case .other: "wrench"
            }
        }
    }

    let id: Int
    let kind: Kind
    let title: String?
    let summary: String
    let detail: String
    let time: Date?
}

struct AgentLog: Equatable {
    private(set) var request = ""
    private(set) var answer = ""
    private(set) var steps: [AgentStep] = []
    private(set) var nextID: Int
    private var lastUserTurn: String?
    private var lastRequestText: String?
    private var commentary: [String: Int] = [:]
    private var assistantTurn: String?
    private var finalText: String?

    private var claudePending: ClaudeText?

    private struct ClaudeText: Equatable {
        let id: String
        let text: String
        let date: Date?
    }

    init(firstID: Int = 0) { nextID = firstID }

    private static let secretPattern = #"(?i)\bBearer[ \t]+[A-Za-z0-9._~+/=\-]+|\b(?:sk-[A-Za-z0-9_\-]+|ghp_[A-Za-z0-9]+|AKIA[A-Z0-9]{16})\b"#

    static func redacted(_ text: String) -> String {
        text.replacingOccurrences(of: secretPattern, with: "•••", options: .regularExpression)
    }

    static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func content(_ value: Any?, ignoring prefixes: [String] = []) -> String {
        func accepted(_ text: String) -> String? {
            let text = clean(text)
            return prefixes.contains(where: { text.hasPrefix($0) }) ? nil : text
        }
        if let text = value as? String { return accepted(text) ?? "" }
        let blocks = value as? [[String: Any]] ?? []
        return blocks.compactMap { block -> String? in
            guard !["tool_result", "tool_use"].contains(block["type"] as? String ?? ""),
                  let text = block["text"] as? String else { return nil }
            return accepted(text)
        }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func codexMessage(_ payload: [String: Any]) -> (user: Bool, text: String, final: Bool?)? {
        let kind = payload["type"] as? String
        let item = payload["item"] as? [String: Any]
        let itemKind = item?["type"] as? String
        let user = kind == "user_message" || (kind == "item_completed" && itemKind == "UserMessage")
        let agent = kind == "agent_message" || (kind == "item_completed" && itemKind == "AgentMessage")
        guard user || agent || kind == "task_complete" else { return nil }
        let text = content(kind == "task_complete" ? payload["last_agent_message"] : (item?["content"] ?? payload["message"]),
                           ignoring: user ? ["<"] : [])
        guard !text.isEmpty else { return nil }
        let phase = (item?["phase"] ?? payload["phase"]) as? String
        let final: Bool? = kind == "task_complete" ? true : phase.map { $0 == "final_answer" }
        return (user, text, final)
    }

    static func title(in head: String) -> String? {
        for line in head.split(separator: "\n") where line.contains("user_message") || line.contains("UserMessage") {
            guard let row = object(Data(line.utf8)), row["type"] as? String == "event_msg",
                  let payload = row["payload"] as? [String: Any], let msg = codexMessage(payload), msg.user,
                  let first = msg.text.split(whereSeparator: \.isNewline).first else { continue }
            let title = first.drop(while: { $0 == "#" || $0.isWhitespace })
            if !title.isEmpty { return String(redacted(String(title)).prefix(60)) }
        }
        return nil
    }

    static func codexURL(path: String) -> URL? {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        let suffix = String(name.suffix(36))
        guard UUID(uuidString: suffix) != nil else { return nil }
        return URL(string: "codex://threads/\(suffix)")
    }

    mutating func consume(_ data: Data, tool: AgentWatch.Tool) {
        guard let row = Self.object(data) else { return }
        let time = (row["timestamp"] as? String).flatMap { stamp in
            (try? Date(stamp, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)))
                ?? (try? Date(stamp, strategy: .iso8601))
        }
        switch tool {
        case .codex: codex(row, time: time)
        case .claude: claude(row, time: time)
        }
    }

    private mutating func codex(_ row: [String: Any], time: Date?) {
        guard let payload = row["payload"] as? [String: Any], let type = payload["type"] as? String else { return }
        if row["type"] as? String == "event_msg" {
            if type == "task_started" { lastRequestText = nil }
            guard let msg = Self.codexMessage(payload) else { return }
            let turn = payload["turn_id"] as? String ?? payload["root_turn_id"] as? String
            if msg.user { setRequest(msg.text, turn: turn) }
            else { codexAssistant(msg.text, time: time, final: msg.final, turn: turn) }
            return
        }
        guard row["type"] as? String == "response_item" else { return }
        switch type {
        case "function_call":
            let name = payload["name"] as? String ?? ""
            let raw = payload["arguments"] as? String ?? ""
            tool(name, input: Self.object(Data(raw.utf8)) ?? [:], raw: raw, time: time)
        case "custom_tool_call":
            let raw = payload["input"] as? String ?? ""
            let name = payload["name"] as? String ?? ""
            if name == "exec", !javascript(raw, time: time) {
                tool(name, input: [:], raw: raw, time: time)
            } else if name != "exec" {
                tool(name, input: [:], raw: raw, time: time)
            }
        case "local_shell_call":
            tool("shell", input: payload["action"] as? [String: Any] ?? [:], raw: "", time: time)
        case "web_search_call":
            tool("web_search", input: payload["action"] as? [String: Any] ?? [:], raw: "", time: time)
        case "image_generation_call":
            // Resim verisi ve araç çıktısı adım ayrıntısına girmez.
            add(.image, detail: payload["prompt"] as? String ?? "", time: time)
        default: break
        }
    }

    private mutating func claude(_ row: [String: Any], time: Date?) {
        guard row["isMeta"] as? Bool != true, row["isSidechain"] as? Bool != true,
              let message = row["message"] as? [String: Any], let role = row["type"] as? String else { return }
        let blocks = message["content"] as? [[String: Any]] ?? []
        if role == "user" {
            let ignored = ["<system-reminder>", "<task-notification>", "<command-name>", "<local-command"]
            let text = Self.content(message["content"], ignoring: ignored)
            if !text.isEmpty {
                lastRequestText = nil
                claudePending = nil
                setRequest(text, turn: nil)
            }
        } else if role == "assistant" {
            let id = message["id"] as? String
            let hasTools = blocks.contains { $0["type"] as? String == "tool_use" } || message["stop_reason"] as? String == "tool_use"
            // Claude aynı mesajın metin ve araç bloklarını ayrı satırlara yazabilir.
            if hasTools, let pending = claudePending, pending.id == id {
                add(.commentary, detail: pending.text, summary: String(pending.text.prefix(200)), time: pending.date)
                if answer == pending.text { answer = "" }
            }
            claudePending = nil
            func safeText(_ text: String) -> String { String(Self.redacted(Self.clean(text)).prefix(4000)) }

            if let text = message["content"] as? String, !Self.clean(text).isEmpty { answer = safeText(text) }
            for block in blocks {
                switch block["type"] as? String {
                case "text":
                    if let raw = block["text"] as? String, !Self.clean(raw).isEmpty {
                        let text = safeText(raw)
                        if hasTools {
                            add(.commentary, detail: text, summary: String(text.prefix(200)), time: time)
                        } else {
                            answer = text
                            if let id, message["stop_reason"] as? String == nil {
                                claudePending = ClaudeText(id: id, text: text, date: time)
                            }
                        }
                    }
                case "tool_use":
                    let input = block["input"] as? [String: Any] ?? [:]
                    let raw = (try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]))
                        .map { String(decoding: $0, as: UTF8.self) } ?? ""
                    tool(block["name"] as? String ?? "", input: input, raw: raw, time: time)
                default: break
                }
            }
        }
    }

    mutating func fillRequest(_ text: String) { if request.isEmpty { request = text } }

    private mutating func setRequest(_ text: String, turn: String?) {
        let cleaned = String(Self.redacted(text).prefix(4000))
        if cleaned == lastRequestText, (turn == nil || lastUserTurn == nil || lastUserTurn == turn) {
            lastUserTurn = turn ?? lastUserTurn
            return
        }
        request = String(cleaned.prefix(600))
        lastRequestText = cleaned
        lastUserTurn = turn
        answer = ""
        commentary.removeAll()
        finalText = nil
        assistantTurn = turn
    }

    private mutating func codexAssistant(_ text: String, time: Date?, final: Bool?, turn: String?) {
        let cleaned = String(Self.redacted(Self.clean(text)).prefix(4000))
        if let turn, let assistantTurn, assistantTurn != turn {
            commentary.removeAll()
            finalText = nil
        }
        assistantTurn = turn ?? assistantTurn
        if final == true {
            answer = cleaned
            finalText = cleaned
            if let id = commentary.removeValue(forKey: cleaned) { steps.removeAll { $0.id == id } }
        } else if cleaned != finalText, commentary[cleaned] == nil {
            commentary[cleaned] = nextID
            add(.commentary, detail: cleaned, summary: String(cleaned.prefix(200)), time: time)
        }
    }

    private static func command(_ input: [String: Any]) -> String? {
        if let cmd = (input["cmd"] ?? input["command"]) as? String { return cmd }
        guard let arguments = input["command"] as? [String], !arguments.isEmpty else { return nil }
        if arguments.count == 3, ["-c", "-lc", "-ic"].contains(arguments[1]) { return arguments[2] }
        return arguments.joined(separator: " ")
    }

    private static func patchFiles(_ patch: String) -> [String] {
        let markers = ["*** Update File: ", "*** Add File: ", "*** Delete File: "]
        var seen = Set<String>()
        return patch.split(whereSeparator: \.isNewline).compactMap { line in
            guard let marker = markers.first(where: { line.hasPrefix($0) }) else { return nil }
            let name = (clean(String(line.dropFirst(marker.count))) as NSString).lastPathComponent
            return seen.insert(name).inserted ? name : nil
        }
    }

    private mutating func tool(_ name: String, input: [String: Any], raw: String, time: Date?) {
        guard !name.isEmpty else { return }
        let path = (input["file_path"] ?? input["path"]) as? String
        switch name {
        case "Bash", "shell", "exec_command":
            let command = Self.command(input) ?? raw
            add(.command, detail: command, title: input["description"] as? String, time: time)
        case "Read", "read_file":
            let detail = path ?? raw
            add(.read, detail: detail, summary: path.map { ($0 as NSString).lastPathComponent }, time: time)
        case "Edit", "Write", "MultiEdit":
            add(.edit, detail: raw.isEmpty ? path ?? "" : raw,
                summary: path.map { ($0 as NSString).lastPathComponent }, time: time)
        case "apply_patch":
            let patch = input["patch"] as? String ?? raw
            let files = Self.patchFiles(patch)
            add(.edit, detail: patch, summary: files.isEmpty ? nil : files.joined(separator: ", "), time: time)
        case "WebSearch", "web_search", "web__run":
            let queries = input["queries"] as? [String]
            add(.search, detail: (input["query"] as? String) ?? queries.flatMap { $0.isEmpty ? nil : $0.joined(separator: "\n") } ?? raw, time: time)
        case "ImageGen", "image_gen", "image_gen__imagegen":
            add(.image, detail: input["prompt"] as? String ?? raw, time: time)
        default:
            add(.other(Self.redacted(name)), detail: raw, time: time)
        }
    }

    private mutating func add(_ kind: AgentStep.Kind, detail: String, summary: String? = nil, title: String? = nil, time: Date?) {
        let safe = String(Self.redacted(detail).prefix(4000))
        let first = safe.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        steps.append(AgentStep(id: nextID, kind: kind, title: title.map { String(Self.redacted($0).prefix(200)) },
                               summary: String(Self.redacted(summary ?? first).prefix(200)), detail: safe, time: time))
        nextID += 1
        if steps.count > 150 {
            let removed = steps.removeFirst()
            if commentary[removed.detail] == removed.id { commentary.removeValue(forKey: removed.detail) }
        }
    }

    /// JavaScript girdisini çalıştırmadan araç çağrılarını ve düz metin argümanlarını ayır.
    private mutating func javascript(_ source: String, time: Date?) -> Bool {
        let tokens = Self.jsTokens.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap { match -> Substring? in
            guard let range = Range(match.range, in: source) else { return nil }
            let token = source[range]
            return token.hasPrefix("//") || token.hasPrefix("/*") ? nil : token
        }
        var found = false
        guard tokens.count >= 4 else { return found }
        for i in 0..<(tokens.count - 3) where tokens[i] == "tools" && tokens[i + 1] == "." && tokens[i + 3] == "(" {
            let name = String(tokens[i + 2])
            let start = i + 4
            var end = start
            var depth = 1
            while end < tokens.count {
                if tokens[end] == "(" { depth += 1 }
                if tokens[end] == ")" { depth -= 1 }
                if depth == 0 { break }
                end += 1
            }
            let args = tokens[start..<end]
            func values(_ keys: Set<String>) -> [String] {
                args.indices.compactMap { j in
                    guard j + 2 < end, args[j + 1] == ":",
                          keys.contains(Self.jsString(args[j]) ?? String(args[j])) else { return nil }
                    return Self.jsString(args[j + 2])
                }
            }
            let raw: String
            if end < tokens.count {
                let endToken = tokens[end]
                raw = String(source[tokens[i].startIndex..<endToken.endIndex])
            } else {
                raw = String(source[tokens[i].startIndex...])
            }
            switch name {
            case "exec_command":
                tool(name, input: values(["cmd"]).first.map { ["cmd": $0] } ?? [:], raw: raw, time: time)
            case "apply_patch":
                tool(name, input: [:], raw: args.first.flatMap(Self.jsString) ?? raw, time: time)
            case "web__run":
                tool(name, input: ["queries": values(["q", "query"])], raw: raw, time: time)
            case "image_gen__imagegen":
                tool(name, input: values(["prompt"]).first.map { ["prompt": $0] } ?? [:], raw: raw, time: time)
            default:
                tool(name, input: [:], raw: raw, time: time)
            }
            found = true
        }
        return found
    }

    private static let jsTokens = try! NSRegularExpression(
        pattern: #"/\*[\s\S]*?\*/|//[^\r\n]*|"(?:\\[\s\S]|[^"\\])*"|'(?:\\[\s\S]|[^'\\])*'|`(?:\\[\s\S]|[^`\\])*`|[A-Za-z_$][\w$]*|\S"#
    )

    private static func jsString(_ token: Substring) -> String? {
        guard let quote = token.first, ["\"", "'", "`"].contains(quote), token.count >= 2, token.last == quote else { return nil }
        let body = token.dropFirst().dropLast()
        if quote == "`", body.contains("${") { return nil }
        var input = body.utf16.makeIterator()
        var output: [UInt16] = []
        while let character = input.next() {
            guard character == 92 else { output.append(character); continue }
            guard let escaped = input.next() else { return nil }
            switch escaped {
            case 110: output.append(10) // \n
            case 114: output.append(13) // \r
            case 116: output.append(9)  // \t
            case 98: output.append(8)
            case 102: output.append(12)
            case 118: output.append(11)
            case 10: break
            case 120, 117:
                let count = escaped == 120 ? 2 : 4
                var hex: [UInt16] = []
                for _ in 0..<count {
                    guard let digit = input.next() else { return nil }
                    hex.append(digit)
                }
                guard let value = UInt16(String(decoding: hex, as: UTF16.self), radix: 16) else { return nil }
                output.append(value)
            default: output.append(escaped)
            }
        }
        return String(decoding: output, as: UTF16.self)
    }
}

// MARK: - Artımlı dosya izleme

private struct AgentLiveSnapshot: Equatable {
    enum Status: Equatable { case loading, ready, missing }
    let status: Status
    var log = AgentLog()
}

@MainActor
private final class AgentLiveReader: ObservableObject {
    @Published private(set) var snapshot = AgentLiveSnapshot(status: .loading)
    private var file: AgentLiveFile?

    func start(path: String?, tool: AgentWatch.Tool) {
        stop()
        guard let path else { snapshot = AgentLiveSnapshot(status: .missing); return }
        snapshot = AgentLiveSnapshot(status: .loading)
        let file = AgentLiveFile(path: path, tool: tool)
        self.file = file
        file.start { [weak self, weak file] snapshot in
            DispatchQueue.main.async { [weak self, weak file] in
                guard let self, let file, self.file === file, self.snapshot != snapshot else { return }
                self.snapshot = snapshot
            }
        }
    }

    func retry(paths: [String]) {
        if let file, paths.contains(file.path) { file.retry() }
    }

    func stop() {
        file?.stop()
        file = nil
        snapshot = AgentLiveSnapshot(status: .loading)
    }

    deinit { file?.stop() }
}

/// Dosya tanıtıcısı, okuma konumu ve çözümleyici aynı seri kuyrukta yaşar.
private final class AgentLiveFile {
    let path: String
    private let tool: AgentWatch.Tool
    private let queue = DispatchQueue(label: "Cubby.AgentLive", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var handle: FileHandle?
    private var send: ((AgentLiveSnapshot) -> Void)?
    private var log = AgentLog()
    private var lines = AgentLogLines()
    private var offset: UInt64 = 0
    private var anchor = Data()
    private var openedBefore = false

    init(path: String, tool: AgentWatch.Tool) {
        self.path = path
        self.tool = tool
    }

    func start(_ update: @escaping (AgentLiveSnapshot) -> Void) {
        queue.async {
            self.send = update
            self.connect()
        }
    }

    func retry() {
        queue.async {
            if self.send != nil, self.source == nil { self.connect() }
        }
    }

    func stop() {
        queue.async {
            self.send = nil
            self.disconnect()
            self.log = AgentLog()
            self.lines = AgentLogLines()
        }
    }

    private func disconnect() {
        source?.cancel()
        source = nil
        handle = nil
    }

    private func connect() {
        let fd = Darwin.open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { send?(AgentLiveSnapshot(status: .missing)); return }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            Darwin.close(fd)
            send?(AgentLiveSnapshot(status: .missing))
            return
        }

        let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
                                                               eventMask: [.extend, .write, .delete, .rename], queue: queue)
        watcher.setCancelHandler { Darwin.close(fd) }
        watcher.setEventHandler { [weak self] in self?.changed() }
        source = watcher
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        self.handle = handle
        watcher.resume()
        do {
            let tailStart = max(0, Int64(info.st_size) - 1_500_000)
            try reset(handle, at: openedBefore ? 0 : UInt64(tailStart))
            let start = offset
            openedBefore = true
            read(handle)
            // Uzun oturumda son istek okunan parçadan daha geride kalır.
            if log.request.isEmpty, let request = earlierRequest(handle, before: start) {
                log.fillRequest(request)
                send?(AgentLiveSnapshot(status: .ready, log: log))
            }
        } catch {
            disconnect()
            send?(AgentLiveSnapshot(status: .missing))
        }
    }

    /// Geriye doğru en çok 60 MB tarar; yalnız istek olabilecek satırları çözer.
    private func earlierRequest(_ handle: FileHandle, before limit: UInt64) -> String? {
        let floor = limit > 60_000_000 ? limit - 60_000_000 : 0
        let marks = (tool == .claude ? ["\"type\":\"user\""] : ["user_message", "UserMessage"]).map { Data($0.utf8) }
        var end = limit, carry = Data()
        while end > floor {
            let start = end > floor + 2_000_000 ? end - 2_000_000 : floor
            guard (try? handle.seek(toOffset: start)) != nil, let chunk = try? handle.read(upToCount: Int(end - start)), !chunk.isEmpty else { return nil }
            var lines = (chunk + carry).split(separator: 10, omittingEmptySubsequences: false)
            carry = start > 0 ? Data(lines.removeFirst()) : Data()
            for line in lines.reversed() where marks.contains(where: { line.range(of: $0) != nil }) {
                var probe = AgentLog()
                probe.consume(Data(line), tool: tool)
                if !probe.request.isEmpty { return probe.request }
            }
            end = start
        }
        return nil
    }

    private func changed() {
        guard let source, let handle else { return }
        if !source.data.intersection([.rename, .delete]).isEmpty {
            disconnect()
            connect()
            return
        }
        read(handle)
    }

    private func reset(_ handle: FileHandle, at start: UInt64) throws {
        lines = AgentLogLines()
        log = AgentLog(firstID: log.nextID)
        anchor = Data()
        offset = start
        if start > 0 {
            try handle.seek(toOffset: start - 1)
            lines.skipFirst = try handle.read(upToCount: 1)?.first != 10
        }
        try handle.seek(toOffset: offset)
    }

    private func read(_ handle: FileHandle) {
        do {
            let end = try handle.seekToEnd()
            let anchorStart = offset - UInt64(anchor.count)
            if end < offset {
                try reset(handle, at: 0)
            } else if !anchor.isEmpty {
                try handle.seek(toOffset: anchorStart)
                if try handle.read(upToCount: anchor.count) != anchor { try reset(handle, at: 0) }
            }
            try handle.seek(toOffset: offset)
            while offset < end, let data = try handle.read(upToCount: Int(min(256_000, end - offset))), !data.isEmpty {
                var parsed = log
                lines.append(data) { parsed.consume($0, tool: tool) }
                log = parsed
                offset += UInt64(data.count)
                anchor = Data((anchor + data).suffix(64))
            }
            send?(AgentLiveSnapshot(status: .ready, log: log))
        } catch {
            disconnect()
            send?(AgentLiveSnapshot(status: .missing))
        }
    }
}

// MARK: - Oturum ekranı

private struct AgentBottom: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

struct AgentLiveView: View {
    @ObservedObject var agents: AgentWatch
    let session: AgentWatch.Session
    let back: () -> Void
    @StateObject private var reader = AgentLiveReader()
    @State private var log = AgentLog()
    @State private var expandedSteps: Set<Int> = []
    @State private var nearBottom = true
    @State private var scrollRevision = 0

    private var current: AgentWatch.Session { agents.sessions.first { $0.id == session.id } ?? session }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if reader.snapshot.status == .missing {
                Card {
                    EmptyNote(icon: "doc", title: L("Bu oturumun kaydı bulunamadı"), text: "")
                }
            } else if reader.snapshot.status == .loading {
                Card { Text(L("Kayıtlar okunuyor…")).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55)) }
            } else {
                HStack(spacing: 10) {
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            message(L("İstenen"), log.request)
                            Divider()
                            message(L("Son cevap"), log.answer)
                        }
                    }
                    .frame(width: 236)
                    Card { steps }
                }
            }
        }
        .onAppear {
            agents.markSeen()
            reader.start(path: session.logPath, tool: session.tool)
        }
        .onDisappear { reader.stop() }
        .onReceive(agents.logChanges) { reader.retry(paths: $0) }
        .onReceive(reader.$snapshot) { snapshot in
            guard log != snapshot.log else { return }
            if nearBottom && log.steps != snapshot.log.steps { scrollRevision += 1 }
            expandedSteps.formIntersection(snapshot.log.steps.map(\.id))
            log = snapshot.log
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            LabeledChip(icon: "chevron.left", title: L("Oturumlar"), action: back)
            Text(current.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(current.tool.rawValue).foregroundStyle(.white.opacity(0.55))
            TimelineView(.periodic(from: .now, by: 20)) { ctx in
                HStack(spacing: 5) {
                    Circle().fill(current.status.color).frame(width: 8, height: 8)
                    Text(current.label(ctx.date)).monospacedDigit().foregroundStyle(current.status.color)
                }
            }
            Spacer(minLength: 4)
            if current.tool == .claude, current.pid != nil {
                LabeledChip(icon: "terminal.fill", title: L("Terminali öne getir")) { agents.reveal(current) }
            } else if current.tool == .codex, let url = AgentLog.codexURL(path: current.id),
                      NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
                LabeledChip(icon: "arrow.up.forward.app.fill", title: L("ChatGPT'de aç")) { NSWorkspace.shared.open(url) }
            }
        }
        .font(.system(size: 11.5))
    }

    private func message(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CardTitle(text: title)
            ScrollView {
                Text((try? AttributedString(markdown: text.isEmpty ? "—" : text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text))
                    .font(.system(size: 11.5))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(text: L("Adımlar"), icon: "list.bullet")
            GeometryReader { viewport in
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(log.steps) { step in stepRow(step) }
                            Color.clear.frame(height: 1)
                                .background(GeometryReader { geometry in
                                    Color.clear.preference(key: AgentBottom.self,
                                                           value: geometry.frame(in: .named("agentSteps")).maxY)
                                })
                                .id("agentEnd")
                        }
                    }
                    .coordinateSpace(name: "agentSteps")
                    .onPreferenceChange(AgentBottom.self) { bottom in
                        nearBottom = (log.steps.isEmpty || bottom != 0) && bottom <= viewport.size.height + 12
                    }
                    .onChange(of: scrollRevision, initial: true) { _, _ in proxy.scrollTo("agentEnd", anchor: .bottom) }
                }
            }
        }
    }

    private func stepRow(_ step: AgentStep) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                if !expandedSteps.insert(step.id).inserted { expandedSteps.remove(step.id) }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: step.kind.icon).frame(width: 14)
                    Text(step.title ?? step.kind.title).fontWeight(.semibold).lineLimit(1)
                    Text(step.summary).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    Spacer(minLength: 4)
                    if let time = step.time {
                        Text(time, format: .dateTime.hour().minute().second()).monospacedDigit().foregroundStyle(.white.opacity(0.55))
                    }
                }
                .font(.system(size: 11))
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(step.detail.isEmpty)
            if expandedSteps.contains(step.id) {
                Text(step.detail)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 5))
            }
        }
    }
}
