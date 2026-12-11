import Foundation
import Testing
@testable import Kutu

private func parse(_ lines: [String], with tool: AgentWatch.Tool) -> AgentLog {
    var log = AgentLog()
    for line in lines { log.consume(Data(line.utf8), tool: tool) }
    return log
}

@Test func codexMessagesAndCommands() throws {
    let log = parse([
        #"{"type":"event_msg","payload":{"type":"user_message","message":"<environment_context>özel</environment_context>"}}"#,
        ##"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","content":[{"text":"# İstek"}]}}}"##,
        #"{"type":"response_item","payload":{"type":"function_call","name":"exec_command","arguments":"{\"cmd\":\"swift test\\nikinci satır\"}"}}"#,
        #"{"type":"response_item","payload":{"type":"function_call_output","output":"GÖSTERME"}}"#,
        #"{"timestamp":"1970-01-01T00:00:00.125Z","type":"response_item","payload":{"type":"local_shell_call","action":{"command":["/bin/zsh","-lc","ls -la"]}}}"#,
        #"{"type":"response_item","payload":{"type":"web_search_call","action":{"query":"hava"}}}"#,
        #"{"type":"response_item","payload":{"type":"image_generation_call","result":"BÜYÜK VERİ"}}"#,
        #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"AgentMessage","phase":"commentary","content":[{"text":"İnceliyorum"}]}}}"#,
        #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"AgentMessage","phase":"final_answer","content":[{"text":"Tamamlandı"}]}}}"#
    ], with: .codex)
    #expect(log.request == "# İstek")
    #expect(log.answer == "Tamamlandı")
    #expect(log.steps.map(\.kind) == [.command, .command, .search, .image, .commentary])
    #expect(log.steps[0].detail == "swift test\nikinci satır")
    #expect(log.steps[1].summary == "ls -la")
    #expect(log.steps[1].time == Date(timeIntervalSince1970: 0.125))
    #expect(log.steps[2].detail == "hava")
    #expect(log.steps[3].detail.isEmpty)
}

@Test func codexDuplicateMessagesUseEvents() {
    let log = parse([
        #"{"type":"event_msg","payload":{"type":"user_message","message":"İstek"}}"#,
        #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","content":[{"text":"İstek"}]}}}"#,
        #"{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"text":"İnceliyorum"}]}}"#,
        #"{"type":"event_msg","payload":{"type":"agent_message","message":"İnceliyorum"}}"#,
        #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"AgentMessage","phase":"commentary","content":[{"text":"İnceliyorum"}]}}}"#,
        #"{"type":"event_msg","payload":{"type":"agent_message","message":"Bitti"}}"#,
        #"{"type":"event_msg","payload":{"type":"task_complete","last_agent_message":"Bitti"}}"#
    ], with: .codex)
    #expect(log.request == "İstek")
    #expect(log.answer == "Bitti")
    #expect(log.steps.map(\.detail) == ["İnceliyorum"])
}

@Test func codexExecDecodesCommandsAndPatches() throws {
    let script = #"""
    const result = await tools.exec_command({cmd:'printf "\u0130\n"',max_output_tokens:10});
    await tools.apply_patch("*** Begin Patch\n*** Update File: Sources/A.swift\n*** Add File: B.swift\n*** Delete File: C.swift\n*** End Patch");
    await tools.web__run({search_query:[{q:"hava durumu"}]});
    await tools.view_image({path:"/tmp/sample.png"});
    """#
    let row: [String: Any] = ["type": "response_item", "payload": ["type": "custom_tool_call", "name": "exec", "input": script]]
    var log = AgentLog()
    log.consume(try JSONSerialization.data(withJSONObject: row), tool: .codex)
    #expect(log.steps.map(\.kind) == [.command, .edit, .search, .other("view_image")])
    #expect(log.steps[0].detail == "printf \"İ\n\"")
    #expect(log.steps[1].summary == "A.swift, B.swift, C.swift")
    #expect(log.steps[2].detail == "hava durumu")
}

@Test func claudeMessagesAndTools() {
    let log = parse([
        #"{"type":"user","message":{"content":"İstek"}}"#,
        #"{"type":"user","isMeta":true,"message":{"content":"metaveri"}}"#,
        #"{"type":"user","isSidechain":true,"message":{"content":"yan görev"}}"#,
        #"{"type":"user","message":{"content":"<local-command-stdout>gizli</local-command-stdout>"}}"#,
        #"{"type":"user","message":{"content":[{"type":"tool_result","content":"ÇIKTI"}]}}"#,
        #"{"type":"assistant","message":{"content":[{"type":"text","text":"Bakıyorum"},{"type":"tool_use","name":"Bash","input":{"command":"swift test","description":"Testleri çalıştır"}},{"type":"tool_use","name":"Read","input":{"file_path":"/tmp/a.swift"}},{"type":"tool_use","name":"Edit","input":{"file_path":"/tmp/b.swift","new_string":"yeni"}},{"type":"tool_use","name":"WebSearch","input":{"query":"hava"}},{"type":"tool_use","name":"Skill","input":{"skill":"swift"}}]}}"#,
        #"{"type":"assistant","message":{"content":"Tamamlandı"}}"#
    ], with: .claude)
    #expect(log.request == "İstek")
    #expect(log.answer == "Tamamlandı")
    #expect(log.steps.map(\.kind) == [.commentary, .command, .read, .edit, .search, .other("Skill")])
    #expect(log.steps[1].title == "Testleri çalıştır")
    #expect(log.steps[2].summary == "a.swift")
    #expect(log.steps[3].summary == "b.swift")
}

@Test func claudeTextAndToolCanShareAMessageAcrossLines() {
    let log = parse([
        #"{"type":"user","message":{"content":[{"type":"text","text":"<system-reminder>atla</system-reminder>"},{"type":"text","text":"Gerçek istek"}]}}"#,
        #"{"type":"assistant","message":{"id":"a","content":[{"type":"text","text":"Dosyaya bakıyorum"}]}}"#,
        #"{"type":"assistant","message":{"id":"a","content":[{"type":"tool_use","name":"Read","input":{"file_path":"/tmp/a.swift"}}]}}"#,
        #"{"type":"assistant","message":{"id":"b","stop_reason":"end_turn","content":[{"type":"text","text":"Bitti"}]}}"#
    ], with: .claude)
    #expect(log.request == "Gerçek istek")
    #expect(log.answer == "Bitti")
    #expect(log.steps.map(\.kind) == [.commentary, .read])
}

@Test func codexImportedAndMissingTasksStayOffList() {
    let head = #"""
    {"type":"session_meta","payload":{"cwd":"/tmp/proje"}}
    {"type":"event_msg","payload":{"type":"user_message","message":"<user_instructions>atla</user_instructions>"}}
    {"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","content":[{"text":"##  İlk gerçek istek\nİkinci satır"}]}}}
    """#
    let start = #"{"type":"event_msg","payload":{"type":"task_started","turn_id":"gerçek"}}"#
    let imported = #"{"type":"event_msg","payload":{"type":"task_complete","turn_id":"external-import-turn-42"}}"#
    let end = #"{"type":"event_msg","payload":{"type":"task_complete","turn_id":"gerçek"}}"#
    #expect(AgentWatch.codex(head: head, tail: start + "\n" + imported, path: "fake.jsonl") == nil)
    #expect(AgentWatch.codex(head: head, tail: end, path: "no-start.jsonl") == nil)
    let session = AgentWatch.codex(head: head, tail: imported + "\n" + start + "\n" + end, path: "real.jsonl")
    #expect(session?.title == "İlk gerçek istek")
    #expect(session?.status == .idle)
}

@Test func logLinesKeepSplitUTF8AndSkipPartialFirstLine() throws {
    var framing = AgentLogLines(skipFirst: true)
    var output: [String] = []
    let bytes = Array("kırpılmış\nçentik\nson".utf8)
    let split = try #require(bytes.firstIndex(of: 10)) + 2
    framing.append(Data(bytes[..<split])) { output.append(String(decoding: $0, as: UTF8.self)) }
    #expect(output.isEmpty)
    framing.append(Data(bytes[split...])) { output.append(String(decoding: $0, as: UTF8.self)) }
    #expect(output == ["çentik"])
    framing.append(Data(" satır\n".utf8)) { output.append(String(decoding: $0, as: UTF8.self)) }
    #expect(output == ["çentik", "son satır"])
}

@Test func logMasksTokensAndValidatesCodexUUID() {
    let text = "sk-example123 ghp_example123 AKIA1234567890123456 Bearer foo.bar-baz"
    #expect(AgentLog.redacted(text) == "••• ••• ••• •••")
    let uuid = "01a260ba-ed08-7bbb-aaaa-aaaa00000000"
    #expect(AgentLog.codexURL(path: "/tmp/rollout-\(uuid).jsonl")?.absoluteString == "codex://threads/\(uuid)")
    #expect(AgentLog.codexURL(path: "/tmp/rollout-\(uuid)-extra.jsonl") == nil)
    #expect(AgentLog.codexURL(path: "/tmp/session.jsonl") == nil)
}

@Test func weatherChoosesLocationBeforeFallback() {
    let fix = Location.Fix(lat: 41.01, lon: 28.98, checked: .distantPast, place: "İstanbul")
    #expect(Weather.source(useLocation: true, fix: fix, city: "Bursa") == .location(lat: 41.01, lon: 28.98))
    #expect(Weather.source(useLocation: true, fix: nil, city: " Bursa ") == .city("Bursa"))
    #expect(Weather.source(useLocation: false, fix: fix, city: "Bursa") == .city("Bursa"))
    #expect(Weather.source(useLocation: false, fix: fix, city: "  ") == .none)
    #expect(Location.rounded(29.5149) == 29.51)
    #expect(Location.rounded(-29.5151) == -29.52)
}

@Test func locationChecksAreDailyWithFailureBackoff() {
    let now = Date(timeIntervalSince1970: 100_000)
    let yesterday = now.addingTimeInterval(-86_400)
    let recent = now.addingTimeInterval(-1)
    #expect(Location.shouldCheck(now: now, checked: nil, failed: nil))
    #expect(Location.shouldCheck(now: now, checked: yesterday, failed: nil))
    #expect(!Location.shouldCheck(now: now, checked: recent, failed: nil))
    #expect(Location.shouldCheck(now: now, checked: recent, failed: nil, manually: true))
    #expect(!Location.shouldCheck(now: now, checked: yesterday, failed: recent))
    #expect(Location.shouldCheck(now: now, checked: nil, failed: recent, manually: true))
    #expect(Location.shouldCheck(now: now, checked: recent, failed: now.addingTimeInterval(-1800)))
}
