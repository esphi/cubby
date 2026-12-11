import Foundation
import Testing
@testable import Kutu

@Test func closedMusicVisibilityUsesPlaybackAndStopTime() {
    func isVisible(playing: Bool = false, radio: Bool = false, stoppedFor: TimeInterval? = nil, hovering: Bool = false) -> Bool {
        ClosedMusicVisibility.isVisible(playing: playing, radioPlaying: radio, stoppedFor: stoppedFor, pointerInside: hovering)
    }
    #expect(isVisible(playing: true, stoppedFor: 40))
    #expect(isVisible(stoppedFor: 10))
    #expect(!isVisible(stoppedFor: 30))
    #expect(!isVisible(stoppedFor: 40))
    #expect(isVisible(stoppedFor: 40, hovering: true))
    #expect(isVisible(radio: true))
    #expect(!isVisible(hovering: true))
}

@Test func musicEdgeProgressTracksSeeksAndLiveStreams() {
    let initial = MusicProgress(position: 20, duration: 100)
    #expect(initial.fraction == 0.2)
    #expect(initial.remaining == 80)
    let forward = MusicProgress(position: 75, duration: 100)
    #expect(forward.fraction == 0.75)
    #expect(forward.remaining == 25)
    let backward = MusicProgress(position: 10, duration: 100)
    #expect(backward.fraction == 0.1)
    #expect(backward.remaining == 90)
    #expect(MusicProgress(position: -1, duration: 100).fraction == 0)
    #expect(MusicProgress(position: 110, duration: 100).remaining == 0)
    let live = MusicProgress(position: 200, duration: 0)
    #expect(live.fraction == 0)
    #expect(live.remaining == 0)
}

@Test func bassRMSFiltersAndKeepsStateAcrossBuffers() {
    let rate = 48_000.0
    var bass = BassRMS(sampleRate: rate)
    var treble = BassRMS(sampleRate: rate)
    let tone: (Double) -> [Float] = { frequency in
        (0..<4_800).map { Float(sin(2 * .pi * frequency * Double($0) / rate)) }
    }
    let low = tone(60)
    bass.add(low.prefix(2_400))
    bass.add(low.suffix(2_400))
    treble.add(tone(2_000))
    let measured = bass.takeLevel()
    #expect(measured > 0.6 && measured < 0.7)
    #expect(treble.takeLevel() < 0.06)
    #expect(bass.takeLevel() == 0)
    #expect(bass.filtered != 0)
}

@Test func musicEdgeSettingMergesWithOlderSettings() {
    let old = Data(#"{"kapaliMuzik":false,"takimlar":["432"]}"#.utf8)
    let merged = Store.mergedSettings(from: old)
    #expect(merged.muzikCizgisi == .ilerleme)
    #expect(!merged.kapaliMuzik)
    #expect(merged.takimlar == ["galatasaray"])

    let current = Data(#"{"kapaliMuzik":false,"muzikCizgisi":"ritim"}"#.utf8)
    #expect(Store.mergedSettings(from: current).muzikCizgisi == .ritim)
}
