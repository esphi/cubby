import Foundation
import Testing
@testable import Kutu

struct SteamRadioTests {
    @Test func steamManifestReadsBothStagesAndStateFlags() throws {
        let manifest = try #require(game(downloaded: 60, staged: 20))
        #expect(manifest.name == "Oyun \"Bir\"")
        #expect(manifest.inProgress)
        #expect(!manifest.paused)
        #expect(manifest.fraction == 0.4)
        #expect(game(downloaded: 60, staged: 20, flags: 518)?.paused == true)
        #expect(game(downloaded: 60, staged: 20, flags: 518)?.inProgress == true)
        #expect(game(downloaded: 100, staged: 100, flags: 4)?.ready == true)
        #expect(game(downloaded: 100, staged: 100, flags: 6)?.ready == false)
        #expect(game(downloaded: 1000, staged: 2000)?.fraction == 1)
        #expect(SteamManifest(source: #" "AppState" { "name" "Oyun" "StateFlags" "4" "#) == nil)
    }

    @Test func valveLibraryFoldersReadModernAndLegacyEntries() throws {
        let source = #"""
        // Steam kitaplıkları
        "LibraryFolders"
        {
            "0" { "path" "/Users/player/Library/Application Support/Steam" "apps" { "11" "234" } }
            "1" { "path" "/Volumes/Oyunlar/Steam Library" }
            2 "/Volumes/Disk/Steam"
            "3" { "path" "goreli/yol" }
            "contentstatsid" "123"
        }
        """#
        let paths = try SteamManifest.libraryRoots(source: "\u{FEFF}" + source).map(\.path)
        #expect(Set(paths) == [
            "/Users/player/Library/Application Support/Steam", "/Volumes/Oyunlar/Steam Library", "/Volumes/Disk/Steam"
        ])
        #expect(throws: ValveKeyValues.ParseError.self) {
            try SteamManifest.libraryRoots(source: #""libraryfolders" { "0" { "path" "/Volumes/Disk }"#)
        }
    }

    @Test func rateUsesRecentThirtySecondsAndResetsAfterPause() throws {
        var rate = SteamDownloadRate()
        rate.record(try #require(game(downloaded: 0, staged: 0)), at: 0)
        #expect(rate.estimate().speed == nil)
        rate.record(try #require(game(downloaded: 20, staged: 0)), at: 20)
        rate.record(try #require(game(downloaded: 80, staged: 10)), at: 40)
        let estimate = rate.estimate()
        #expect(abs((try #require(estimate.speed)) - 70.0 / 30) < 0.0001)
        #expect(abs((try #require(estimate.remaining)) - 110.0 / (80.0 / 30)) < 0.0001)
        rate.record(try #require(game(downloaded: 80, staged: 10, flags: 518)), at: 41)
        #expect(rate.estimate().speed == nil)
        rate.record(try #require(game(downloaded: 81, staged: 10)), at: 45)
        #expect(rate.estimate().remaining == nil)
        rate.record(try #require(game(downloaded: 82, staged: 10)), at: 77)
        #expect(rate.estimate().speed == nil)
    }

    @Test func radioResponseUsesHTTPSResolvedStreamsAndDeduplicates() throws {
        let data = Data(#"""
        [
            {"stationuuid":"11111111-1111-4111-8111-111111111111","name":" Radyo Bir ","url":"http://test.invalid/source","url_resolved":"https://test.invalid/live"},
            {"stationuuid":"11111111-1111-4111-8111-111111111111","name":"Kopya","url_resolved":"https://test.invalid/other"},
            {"stationuuid":"22222222-2222-4222-8222-222222222222","name":"HTTP","url":"https://test.invalid/source","url_resolved":"http://test.invalid/live"},
            {"stationuuid":"33333333-3333-4333-8333-333333333333","name":"Radyo İki","url":"https://example.invalid/live","url_resolved":""},
            {"stationuuid":"bozuk","name":"Geçersiz","url_resolved":"https://test.invalid/live"},
            {"stationuuid":"44444444-4444-4444-8444-444444444444","name":"Yerel dosya","url_resolved":"file:///var/stream"}
        ]
        """#.utf8)
        let rows = try RadioDirectory.stations(from: data)
        #expect(rows.map(\.name) == ["Radyo Bir", "Radyo İki"])
        #expect(rows.map(\.stream.absoluteString) == ["https://test.invalid/live", "https://example.invalid/live"])
    }

    @Test func radioRequestUsesCountryPopularityAndEscapesSearch() throws {
        let request = try #require(RadioDirectory.request(host: "de1.api.radio-browser.info", country: "TR", query: "Türk & caz", offset: 0))
        let url = try #require(request.url)
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(url.scheme == "https")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Cubby/1.0")
        #expect(query.contains(.init(name: "countrycode", value: "TR")))
        #expect(query.contains(.init(name: "name", value: "Türk & caz")))
        #expect(query.contains(.init(name: "order", value: "clickcount")))
        #expect(query.contains(.init(name: "limit", value: "30")))
    }

    private func game(downloaded: UInt64, staged: UInt64, flags: UInt64 = 1_048_832) -> SteamManifest? {
        SteamManifest(source: """
        "AppState"
        {
            "name" "Oyun \\"Bir\\""
            "StateFlags" "\(flags)"
            "BytesToDownload" "100"
            "BytesDownloaded" "\(downloaded)"
            "BytesToStage" "100"
            "BytesStaged" "\(staged)"
        }
        """)
    }
}
