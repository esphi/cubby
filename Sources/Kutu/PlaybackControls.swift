import SwiftUI

struct RewindButton: View {
    @ObservedObject var media: NowPlaying

    var body: some View {
        CircleButton(icon: "gobackward.10", help: L("10 sn geri")) { media.rewindTenSeconds() }
    }
}

extension Track {
    var playerGuard: String {
        let escape: (String) -> String = {
            $0.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\r", with: "\\r")
                .replacingOccurrences(of: "\n", with: "\\n")
        }
        return """
          set t to current track
          considering case
            if name of t is not "\(escape(title))" or artist of t is not "\(escape(artist))" then return ""
          end considering
        """
    }
}

extension MediaScript {
    static func rewindTenSeconds(_ track: Track) async -> Double? {
        await playerPosition(track, action: """
            set p to player position - 10
            if p < 0 then set p to 0
            set player position to p
            return p as string
            """)
    }

    static func meetingPlayback(_ track: Track, pausedAt: Double?) async -> Double? {
        if let pausedAt {
            guard pausedAt.isFinite else { return nil }
            return await playerPosition(track, action: """
                if player state is not paused then return ""
                set delta to player position - \(pausedAt)
                if delta < -0.005 or delta > 0.005 then return ""
                play
                return player position as string
                """)
        }
        return await playerPosition(track, action: """
            if player state is not playing then return ""
            pause
            if player state is not paused then return ""
            return player position as string
            """)
    }

    private static func playerPosition(_ track: Track, action: String) async -> Double? {
        let output = await run("""
            tell application "\(track.appName)"
            \(track.playerGuard)
            \(action)
            end tell
            """)
        guard let output, let position = Double(output.replacingOccurrences(of: ",", with: ".")),
              position.isFinite else { return nil }
        return position
    }
}
