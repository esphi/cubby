import XCTest
@testable import Kutu

final class KutuTests: XCTestCase {
    // MARK: Maç

    private func raw(_ status: String, _ h: String?, _ a: String?, minute: String? = nil) -> [String: Any] {
        ["url": "/football/match/x/1/", "time": "2026-12-10T17:45:00+00:00", "status": status, "competition": "UEFA Europa Conference League",
         "home": "Trabzonspor", "home_slug": "trabzonspor", "home_score": h as Any? ?? NSNull(),
         "away": "FK Jablonec", "away_slug": "fk-jablonec", "away_score": a as Any? ?? NSNull(), "live_minute": minute as Any? ?? NSNull()]
    }

    func testMatchParsing() throws {
        let pre = try XCTUnwrap(Matches.match(from: raw("upcoming", nil, nil)))
        XCTAssertEqual(pre.state, "pre")
        XCTAssertNil(pre.home.score)
        XCTAssertEqual(pre.home.abbr, "TS")
        XCTAssertEqual(pre.away.abbr, "FKJ")
        let live = try XCTUnwrap(Matches.match(from: raw("live", "1", "0", minute: "23")))
        XCTAssertEqual(live.clock, "23'")
        XCTAssertNil(Matches.match(from: ["status": "live"]))
    }

    func testGoalOnlyWhenScoreRises() throws {
        func m(_ s: String, _ h: String?, _ a: String?) throws -> Matches.Match { try XCTUnwrap(Matches.match(from: raw(s, h, a))) }
        XCTAssertNotNil(Matches.goalText(old: try m("live", "0", "0"), new: try m("live", "1", "0")))
        XCTAssertNil(Matches.goalText(old: try m("live", "1", "0"), new: try m("live", "1", "0")))
        XCTAssertNil(Matches.goalText(old: try m("live", "1", "0"), new: try m("live", "0", "0")), "iptal edilen gol")
        XCTAssertNil(Matches.goalText(old: try m("live", nil, nil), new: try m("live", "2", "1")), "skor bilinmiyorken gol sayma")
    }

    // MARK: Claude / Codex

    func testClaudeStatus() throws {
        func s(_ st: String) throws -> AgentWatch.Session {
            try XCTUnwrap(AgentWatch.claude(Data(#"{"pid":42,"cwd":"/Users/x/pusu","status":"\#(st)","statusUpdatedAt":1796914536283}"#.utf8), path: "a.json"))
        }
        XCTAssertEqual(try s("busy").status, .working)
        XCTAssertEqual(try s("idle").status, .idle)
        XCTAssertEqual(try s("waiting").status, .waiting)
        XCTAssertEqual(try s("busy").folder, "pusu")
        XCTAssertNil(AgentWatch.claude(Data("{".utf8), path: "a.json"), "yarım yazılmış dosya")
    }

    func testCodexStatusIgnoresMessageText() {
        func line(_ t: String, _ extra: String = "") -> String { #"{"timestamp":"2026-12-04T17:36:24.472Z","type":"event_msg","payload":{"type":"\#(t)"\#(extra)}}"# }
        let head = #"{"type":"session_meta","payload":{"cwd":"/Users/x/kesen"}}"#
        func st(_ lines: [String]) -> AgentWatch.Status? { AgentWatch.codex(head: head, tail: lines.joined(separator: "\n"), path: "b.jsonl")?.status }
        XCTAssertEqual(st([line("task_started")]), .working)
        XCTAssertEqual(st([line("task_started"), line("task_complete")]), .idle)
        XCTAssertEqual(st([line("task_complete"), line("task_started"), line("agent_message", #","message":"task_complete yazdım""#)]), .working)
        XCTAssertEqual(AgentWatch.codex(head: head, tail: line("task_started"), path: "b.jsonl")?.folder, "kesen")
        XCTAssertNil(AgentWatch.codex(head: head, tail: "", path: "b.jsonl"))
    }

    func testAttention() {
        let t = Date()
        func s(_ st: AgentWatch.Status, _ ago: Double) -> AgentWatch.Session {
            .init(id: "a", tool: .claude, pid: 1, folder: "", status: st, since: t.addingTimeInterval(-ago))
        }
        XCTAssertTrue(AgentWatch.needsAttention(old: s(.working, 60), new: s(.idle, 0), now: t))
        XCTAssertFalse(AgentWatch.needsAttention(old: s(.working, 5), new: s(.idle, 0), now: t))
        XCTAssertTrue(AgentWatch.needsAttention(old: s(.working, 5), new: s(.waiting, 0), now: t))
        XCTAssertFalse(AgentWatch.needsAttention(old: s(.idle, 60), new: s(.idle, 0), now: t))
    }

    // MARK: Küçük hesaplar

    func testLevelSteps() {
        XCTAssertEqual(Levels.stepped(0.5, by: 1.0 / 16), 0.5625, accuracy: 1e-6)
        XCTAssertEqual(Levels.stepped(0.5, by: -1.0 / 16), 0.4375, accuracy: 1e-6)
        XCTAssertEqual(Levels.stepped(0.43, by: 1.0 / 16), 0.4375, accuracy: 1e-6)
        XCTAssertEqual(Levels.stepped(1, by: 1.0 / 16), 1)
        XCTAssertEqual(Levels.stepped(0.01, by: -1.0 / 16), 0)
    }

    func testSmallHelpers() {
        XCTAssertEqual(Downloads.cleanName(URL(fileURLWithPath: "/a/film.mp4.crdownload")), "film.mp4")
        XCTAssertEqual(Downloads.cleanName(URL(fileURLWithPath: "/a/film.mp4")), "film.mp4")
        XCTAssertEqual(NotchController.eyeMinutes(19, idle: 10), 20)
        XCTAssertEqual(NotchController.eyeMinutes(19, idle: 400), 0)
        XCTAssertEqual(ScreenPick.searchURL("iki\nsatır & işaret")?.absoluteString, "https://www.google.com/search?q=iki%20sat%C4%B1r%20%26%20i%C5%9Faret")
        XCTAssertEqual(CubbyLiveView.gaze(from: .zero, to: CGPoint(x: 900, y: 0)).x, 1, accuracy: 1e-6)
    }

    // MARK: Yerel yapay zekâ

    func testDueComesFromTheTextNotTheModel() throws {
        let cal = Calendar.current, now = Date()
        func day(_ n: Int) -> DateComponents { cal.dateComponents([.year, .month, .day], from: cal.date(byAdding: .day, value: n, to: now)!) }
        XCTAssertEqual(LocalAI.due("yarın", in: "Yarın faturayı öde"), day(1))
        XCTAssertNil(LocalAI.due("28 Aralık", in: "Sınav yakında"), "yazıda olmayan tarih")
        XCTAssertNil(LocalAI.due("haftaya salı", in: "haftaya salı görüşelim"), "belirsiz")
        XCTAssertNil(LocalAI.due("", in: "x"))
        XCTAssertNil(LocalAI.due("12.01.2020", in: "12.01.2020"), "geçmiş")
        let t = try XCTUnwrap(LocalAI.due("tomorrow at 3pm", in: "Dentist tomorrow at 3pm"))
        XCTAssertEqual([t.day, t.hour, t.minute], [day(1).day, 15, 0])
        XCTAssertEqual(LocalAI.due("tomorrow\nat 15:40", in: "tomorrow\nat 15:40")?.minute, 40, "iki satıra bölünmüş")
        let y = cal.component(.year, from: now) + 1
        let d = try XCTUnwrap(LocalAI.due("12.01.\(y)", in: "Son gün 12.01.\(y)"))
        XCTAssertEqual([d.year, d.month, d.day, d.hour], [y, 1, 12, nil])
    }

    // MARK: Claude limitleri ve çentiğin sol tarafı

    func testClaudeUsageOutput() throws {
        let iso = ISO8601DateFormatter()
        let now = iso.date(from: "2026-12-10T16:00:00Z")!
        let l = AIUsage.parseLimits("""
        You are currently using your subscription to power your Claude Code usage

        Current session: 62% used · resets Dec 10 at 9:50pm (Europe/Istanbul)
        Current week (all models): 8% used · resets Dec 17 at 4am (Europe/Istanbul)
        Current week (Opus): 0% used
          83%  Start fresh when you switch tasks
        """, now: now)
        XCTAssertEqual(l.map(\.name), ["session", "all models", "Opus"])
        XCTAssertEqual(l.map(\.window.percent), [62, 8, 0])
        XCTAssertEqual(l[0].window.resetsAt, iso.date(from: "2026-12-10T18:50:00Z"))
        XCTAssertEqual(l[1].window.resetsAt, iso.date(from: "2026-12-17T01:00:00Z"))
        let ny = AIUsage.parseLimits("Current week (all models): 8% used · resets Jan 2 at 4am (Europe/Istanbul)", now: iso.date(from: "2026-12-30T10:00:00Z")!)
        XCTAssertEqual(ny.first?.window.resetsAt, iso.date(from: "2027-01-02T01:00:00Z"), "yılbaşı")
        XCTAssertTrue(AIUsage.parseLimits("Total cost: $0.00").isEmpty)
    }

    func testLeftSideAlwaysFitsItsContent() {
        for w in stride(from: CGFloat(0), through: 150, by: 10) {
            XCTAssertGreaterThanOrEqual(NotchController.side(base: 74, left: w), w + 18, "kameranın altına taşar")
        }
        XCTAssertEqual(NotchController.side(base: 0, left: 40), 0)
    }
}
