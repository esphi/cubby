import Foundation
import Testing
@testable import Kutu

@Test(arguments: [
    NotchController.Activity.offline, .meeting, .agentDone, .charging, .match,
    .focus, .lowBattery, .download, .agentWorking, .music, .timer, .none,
])
func kapaliCentikOnceligi(_ expected: NotchController.Activity) {
    let ordered: [NotchController.Activity] = [
        .offline, .meeting, .agentDone, .charging, .match, .focus,
        .lowBattery, .download, .agentWorking, .music, .timer, .none,
    ]
    let candidates = Set(ordered.drop(while: { $0 != expected }))
    #expect(NotchController.closedActivity(isActive: candidates.contains) == expected)
}

@Test func ilkKurulumVeEskiAyarlar() {
    let fresh = Store.mergedSettings(from: nil)
    #expect(fresh.takimlar.isEmpty)
    #expect(fresh.gizliSekmeler == ["prompter"])
    let old = Store.mergedSettings(from: Data("{}".utf8))
    #expect(old.takimlar == Matches.presets.map(\.id))
    #expect(old.gizliSekmeler.isEmpty)
    let custom = Data(#"{"takimlar":["fenerbahce"],"gizliSekmeler":["pano"],"kapaliPil":false}"#.utf8)
    var expected = Settings()
    expected.takimlar = ["fenerbahce"]
    expected.gizliSekmeler = ["pano"]
    expected.kapaliPil = false
    #expect(Store.mergedSettings(from: custom) == expected)
}
