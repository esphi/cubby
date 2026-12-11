import Foundation
import Testing
@testable import Kutu

@Test func claudeUsageContinuesPartialLinesAndResetsAfterTruncation() throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appendingPathComponent("cubby-usage-\(UUID())", isDirectory: true)
    try manager.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: root) }
    let file = root.appendingPathComponent("fixture.jsonl")
    let now = Date()
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let stamp = formatter.string(from: now.addingTimeInterval(-30))
    let line = #"{"type":"assistant","timestamp":"\#(stamp)","input_tokens":2,"output_tokens":3}"# + "\n"

    let half = line.index(line.startIndex, offsetBy: line.count / 2)
    try Data((line + line[..<half]).utf8).write(to: file)
    let logs = ClaudeUsageLogs()
    #expect(logs.read(in: root, now: now)?.messages5h == 1)
    #expect(logs.read(in: root, now: now)?.tokens5h == 5)

    let handle = try FileHandle(forWritingTo: file)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data(line[half...].utf8))
    try handle.close()
    #expect(logs.read(in: root, now: now)?.tokens5h == 10)
    #expect(logs.read(in: root, now: now.addingTimeInterval(6 * 3600))?.messagesWeek == 2)
    #expect(logs.read(in: root, now: now.addingTimeInterval(6 * 3600))?.messages5h == 0)

    try Data(line.utf8).write(to: file)
    #expect(logs.read(in: root, now: now)?.messagesWeek == 1)
}

@Test func scriptArtworkDecodesRawAppleScriptBytes() {
    #expect(MediaScript.artwork("«data JPEGFFd800»") == Data([0xff, 0xd8, 0]))
    #expect(MediaScript.artwork("«data JPEGZZ»") == nil)
}

@Test func clipboardStorageRespectsPersistenceAndCleansOnlyItsOwnPNGs() async throws {
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appendingPathComponent("cubby-pano-\(UUID())", isDirectory: true)
    try manager.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: root) }
    let files = ClipboardFiles(root: root, persistent: false)
    func write(_ name: String) async -> Bool {
        await withCheckedContinuation { continuation in
            files.write(Data([1, 2, 3]), named: name) { continuation.resume(returning: $0) }
        }
    }
    let directory = root.appendingPathComponent("pano-resim")
    #expect(await write("transient.png") == false)
    #expect(!manager.fileExists(atPath: directory.path))

    files.setPersistent(true)
    #expect(await write("kept.png"))
    let orphan = directory.appendingPathComponent("orphan.png")
    let other = directory.appendingPathComponent("note.txt")
    let outside = root.appendingPathComponent("outside.png")
    for file in [orphan, other, outside] { try Data([1]).write(to: file) }
    files.clean(keeping: ["kept.png"], removeIndex: false)
    #expect(await write("barrier.png"))
    #expect(!manager.fileExists(atPath: orphan.path))
    for file in [directory.appendingPathComponent("kept.png"), other, outside] {
        #expect(manager.fileExists(atPath: file.path))
    }

    files.remove(["kept.png"])
    files.setPersistent(false)
    #expect(await write("transient.png") == false)
    #expect(!manager.fileExists(atPath: directory.appendingPathComponent("kept.png").path))
}
