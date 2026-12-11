import Darwin
import Foundation
import Testing
@testable import Kutu

struct ClaudePermissionTests {
    private let command = ClaudePermissionSettings.command(for: "/Applications/Cubby's App.app/Contents/MacOS/Kutu")
    private let bash = Data(#"{"hook_event_name":"PermissionRequest","cwd":"/tmp/cubby","tool_name":"Bash","tool_input":{"command":"swift test"}}"#.utf8)

    @Test(arguments: ["{}", #"{"theme":"dark","permissions":{"allow":["Read"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"stop"}]}]}}"#])
    func installsOnce(_ json: String) throws {
        let initial = Data(json.utf8)
        let result = try ClaudePermissionSettings.edit(initial, change: .install, command: command)
        let root = try #require(try JSONSerialization.jsonObject(with: result) as? NSDictionary)
        let original = try #require(try JSONSerialization.jsonObject(with: initial) as? NSDictionary)
        #expect(root["theme"] as? String == original["theme"] as? String)
        #expect(root["permissions"] as? NSDictionary == original["permissions"] as? NSDictionary)
        let hooks = try #require(root["hooks"] as? NSDictionary)
        #expect(hooks["Stop"] as? NSArray == (original["hooks"] as? NSDictionary)?["Stop"] as? NSArray)
        let groups = try #require(hooks["PermissionRequest"] as? [[String: Any]])
        let list = try #require(groups.first?["hooks"] as? [[String: Any]])
        #expect(groups.count == 1)
        #expect(list.count == 1)
        #expect(list.first?["command"] as? String == command)
        #expect(list.first?["timeout"] as? Int == 130)
        #expect(command == #"'/Applications/Cubby'\''s App.app/Contents/MacOS/Kutu' --claude-izin"#)
        #expect(try ClaudePermissionSettings.edit(result, change: .install, command: command) == result)
    }

    @Test func keepsOtherHooksWhenMovingAndRemoving() throws {
        let input = Data(#"{"hooks":{"PermissionRequest":[{"matcher":"Bash","hooks":[{"type":"command","command":"other","timeout":130}]}]}}"#.utf8)
        #expect(try ClaudePermissionSettings.edit(input, change: .relocate, command: command) == input)
        let installed = try ClaudePermissionSettings.edit(input, change: .install, command: command)
        let moved = ClaudePermissionSettings.command(for: "/tmp/Kutu")
        let updated = try ClaudePermissionSettings.edit(installed, change: .relocate, command: moved, previous: command)
        #expect(String(decoding: updated, as: UTF8.self).contains(moved))
        let removed = try ClaudePermissionSettings.edit(updated, change: .remove, command: moved)
        #expect(try JSONSerialization.jsonObject(with: removed) as? NSDictionary
                == JSONSerialization.jsonObject(with: input) as? NSDictionary)
    }

    @Test(arguments: ["{", "", "[]", #"{"theme":"dark",}"#, #"{"theme":"dark","theme":"light"}"#, #"{"hooks":false}"#, #"{"hooks":{"PermissionRequest":"x"}}"#])
    func rejectsBrokenSettings(_ json: String) {
        #expect(throws: ClaudePermissionSettings.Failure.self) {
            try ClaudePermissionSettings.edit(Data(json.utf8), change: .install, command: command)
        }
    }

    @Test func fileUpdateKeepsSymlinkModeAndFirstBackup() throws {
        let dir = try temporaryDirectory()
        let target = dir.appendingPathComponent("target.json")
        let link = dir.appendingPathComponent("settings.json")
        let backup = dir.appendingPathComponent("settings.json.cubby-yedek")
        let original = Data(#"{"theme":"dark"}"#.utf8)
        try original.write(to: target)
        #expect(chmod(target.path, 0o640) == 0)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "target.json")
        try ClaudePermissionSettings.update(link, change: .install, command: command, previous: nil)
        #expect(try Data(contentsOf: backup) == original)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == "target.json")
        var info = stat()
        #expect(stat(target.path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o640)
        try ClaudePermissionSettings.update(link, change: .remove, command: command, previous: nil)
        #expect(try Data(contentsOf: backup) == original)
        #expect(!String(decoding: try Data(contentsOf: target), as: UTF8.self).contains("--claude-izin"))
    }

    @Test func brokenFileIsUntouched() throws {
        let dir = try temporaryDirectory()
        let url = dir.appendingPathComponent("settings.json")
        let broken = Data("{".utf8)
        try broken.write(to: url)
        #expect(throws: ClaudePermissionSettings.Failure.self) {
            try ClaudePermissionSettings.update(url, change: .install, command: command, previous: nil)
        }
        #expect(try Data(contentsOf: url) == broken)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("settings.json.cubby-yedek").path))
    }

    @Test func makesInvisibleScalarsVisible() throws {
        #expect(ClaudePermissionRequest.visible("a\u{202E}\u{200B}\u{034F}\t\r\n") ==
                "a⟨U+202E⟩⟨U+200B⟩⟨U+034F⟩⇥   ⟨U+000D⟩ ↵\n")
        let request = try #require(ClaudePermissionRequest(Data(#"{"hook_event_name":"PermissionRequest","cwd":"/tmp","tool_name":"mcp__tool","tool_input":{"field":"a\t\u202e","value":[true,1,null]}}"#.utf8)))
        #expect(request.detail.contains("a⟨U+0009⟩⟨U+202E⟩"))
        #expect(request.detail.contains("true"))
        #expect(request.detail.contains("null"))
    }

    @Test(arguments: ["not json", "{}", #"{"hook_event_name":"PreToolUse","tool_name":"Bash","cwd":"/tmp","tool_input":{"command":"x"}}"#,
                      #"{"hook_event_name":"PermissionRequest","tool_name":"Bash","cwd":"/tmp","tool_input":{"command":false}}"#])
    func invalidRequestsProduceNoOutput(_ json: String) throws {
        let input = Data(json.utf8)
        #expect(ClaudePermissionRequest(input) == nil)
        let url = try temporaryDirectory().appendingPathComponent("off.sock")
        #expect(ClaudePermissionWire.exchange(input, at: url, until: ClaudePermissionWire.deadline(1)).isEmpty)
    }

    @Test(arguments: [ClaudePermissionDecision.allow, .deny])
    @MainActor func socketRoundTrip(_ decision: ClaudePermissionDecision) async throws {
        let url = try temporaryDirectory().appendingPathComponent("test.sock")
        let server = ClaudePermissionSocket(url: url)
        server.shouldPresent = { true }
        server.onChange = { [weak server] cards in
            if let first = cards.first { server?.answer(first.request.id, decision) }
        }
        let fd = try attachSocketPair(to: server)
        defer { server.stop() }
        let bytes = await clientOutput(bash, connected: fd, timeout: 2)
        let json = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let hook = try #require(json["hookSpecificOutput"] as? [String: Any])
        let output = try #require(hook["decision"] as? [String: String])
        #expect(hook["hookEventName"] as? String == "PermissionRequest")
        #expect(output == (decision == .allow
                          ? ["behavior": "allow"]
                          : ["behavior": "deny", "message": "Kullanıcı çentikten reddetti"]))
    }

    @Test @MainActor func timeoutReturnsNothingAndDisconnectClearsCard() async throws {
        let url = try temporaryDirectory().appendingPathComponent("test.sock")
        let server = ClaudePermissionSocket(url: url)
        server.shouldPresent = { true }
        let fd = try attachSocketPair(to: server)
        defer { server.stop() }
        var counts: [Int] = []
        server.onChange = { counts.append($0.count) }
        let output = await clientOutput(bash, connected: fd, timeout: 0.4)
        #expect(output.isEmpty)
        for _ in 0..<50 {
            if counts.last == 0 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(counts == [1, 0])
    }

    @Test @MainActor func questionCannotBeApproved() async throws {
        let input = Data(#"{"hook_event_name":"PermissionRequest","cwd":"/tmp","tool_name":"AskUserQuestion","tool_input":{"questions":[]}}"#.utf8)
        let url = try temporaryDirectory().appendingPathComponent("test.sock")
        let server = ClaudePermissionSocket(url: url)
        server.shouldPresent = { true }
        server.onChange = { [weak server] cards in
            if let first = cards.first {
                #expect(first.request.question)
                server?.answer(first.request.id, .allow)
            }
        }
        let fd = try attachSocketPair(to: server)
        defer { server.stop() }
        #expect(await clientOutput(input, connected: fd, timeout: 2).isEmpty)
    }

    @Test func malformedReplyProducesNoOutput() async throws {
        var fds: [Int32] = [-1, -1]
        try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        let frameSize = bash.count + 4
        let peer = fds[0]
        let reply = Task.detached {
            let stream = FileHandle(fileDescriptor: peer, closeOnDealloc: true)
            defer { try? stream.close() }
            var left = frameSize
            while left > 0 {
                guard let part = try stream.read(upToCount: left), !part.isEmpty else { return }
                left -= part.count
            }
            try stream.write(contentsOf: Data("AA".utf8))
        }
        #expect(await clientOutput(bash, connected: fds[1], timeout: 2).isEmpty)
        try await reply.value
    }

    @Test @MainActor func socketPathAndStdinRoundTrip() async throws {
        let url = try temporaryDirectory().appendingPathComponent("test.sock")
        let server = ClaudePermissionSocket(url: url)
        server.shouldPresent = { true }
        server.onChange = { [weak server] cards in
            if let card = cards.first { server?.answer(card.request.id, .allow) }
        }
        let listening = server.start()
        if !listening, try pathBindIsForbidden(url) {
            withKnownIssue("Çalışma ortamı dosya yoluna Unix soketi bağlamayı engelliyor.") {
                #expect(listening)
            }
            return
        }
        try #require(listening)
        defer { server.stop() }
        var info = stat()
        #expect(lstat(url.path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o600)

        let input = Pipe()
        try input.fileHandleForWriting.write(contentsOf: bash)
        try input.fileHandleForWriting.close()
        let output = await Task.detached {
            ClaudePermissionWire.hookOutput(inputFD: input.fileHandleForReading.fileDescriptor, at: url, timeout: 2)
        }.value
        #expect(output == ClaudePermissionDecision.allow.output)
    }

    private func pathBindIsForbidden(_ url: URL) throws -> Bool {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        try #require(fd >= 0)
        defer { close(fd) }
        let probe = url.deletingLastPathComponent().appendingPathComponent("probe.sock")
        let result = ClaudePermissionWire.address(probe) { bind(fd, $0, $1) }
        return result < 0 && errno == EPERM
    }

    @MainActor private func attachSocketPair(to server: ClaudePermissionSocket) throws -> Int32 {
        var fds: [Int32] = [-1, -1]
        try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        server.acceptClient(fds[0])
        return fds[1]
    }

    private func clientOutput(_ input: Data, connected fd: Int32, timeout: TimeInterval) async -> Data {
        await Task.detached {
            defer { close(fd) }
            return ClaudePermissionWire.exchange(input, connected: fd, until: ClaudePermissionWire.deadline(timeout))
        }.value
    }

    private func temporaryDirectory() throws -> URL {
        let dir = URL(fileURLWithPath: "/tmp/ci-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        return dir
    }
}
