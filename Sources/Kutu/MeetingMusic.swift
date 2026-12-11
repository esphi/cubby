import AppKit

@MainActor
final class MeetingMusic {
    private var microphones: [String: TimeInterval] = [:]
    private var timer: Timer?
    private var attempted = false
    private var request: Task<Void, Never>?
    private var resumeRequest: Task<Void, Never>?
    private var owned: (track: Track, position: Double)?
    private var revision = 0

    func update(_ apps: Set<String>, media: NowPlaying) {
        let now = ProcessInfo.processInfo.systemUptime
        microphones = Dictionary(uniqueKeysWithValues: apps.map { ($0, microphones[$0] ?? now) })
        timer?.invalidate()
        timer = nil
        guard let first = microphones.values.min() else {
            attempted = false
            resume(media)
            return
        }
        resumeRequest?.cancel()
        guard !attempted, request == nil else { return }
        let timer = Timer(timeInterval: max(0.01, first + 2.01 - now), repeats: false) { [weak self, weak media] _ in
            MainActor.assumeIsolated {
                if let media { self?.pause(media) }
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func invalidate() {
        request?.cancel()
        resumeRequest?.cancel()
        revision += 1
        owned = nil
    }

    func playbackChanged(state: String, matchesTrack: Bool, positionChanged: Bool) {
        guard request != nil || owned != nil else { return }
        if state == "Playing" || state == "Stopped" || !matchesTrack || positionChanged { invalidate() }
    }

    private func pause(_ media: NowPlaying) {
        attempted = true
        guard let track = media.track, media.playing else { return }
        let revision = self.revision
        request = Task { [weak self, weak media] in
            guard let self, let media else { return }
            let wasPaused = await media.meetingCommand(track: track, pausedAt: nil)
            request = nil
            guard revision == self.revision, let position = wasPaused else { return }
            owned = (track, position)
            if microphones.isEmpty { resume(media) }
        }
    }

    private func resume(_ media: NowPlaying) {
        guard let owned, resumeRequest == nil else { return }
        let revision = self.revision
        resumeRequest = Task { [weak self, weak media] in
            guard let self else { return }
            defer {
                resumeRequest = nil
                if microphones.isEmpty, Task.isCancelled, revision == self.revision, let media {
                    resume(media)
                }
            }
            guard let media, microphones.isEmpty, revision == self.revision, !Task.isCancelled else { return }
            let position = await media.meetingCommand(track: owned.track, pausedAt: owned.position)
            if revision == self.revision, position != nil || !Task.isCancelled {
                self.owned = nil
            }
        }
    }

    nonisolated static func microphoneApp(path: String?) -> String? {
        guard let path, let end = path.range(of: ".app/", options: .caseInsensitive) else { return nil }
        let app = String(path[..<end.upperBound].dropLast())
        let name = URL(fileURLWithPath: app).deletingPathExtension().lastPathComponent.lowercased()
        guard !["music", "spotify", "terminal", "iterm", "iterm2", "warp", "ghostty", "alacritty", "kitty", "wezterm", "rio", "tabby", "hyper"].contains(name) else { return nil }
        return app
    }
}

