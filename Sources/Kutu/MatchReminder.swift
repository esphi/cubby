import AppKit

@MainActor
final class MatchReminder {
    private var timer: Timer?
    private var notified = Set<String>()

    func schedule(_ matches: [Matches.Match], settings: Settings, notify: @escaping (Matches.Match) -> Void) {
        timer?.invalidate()
        timer = nil
        guard settings.macUyari else { return }
        let teams = Set(settings.takimlar)
        let now = Date()
        let fixtures = matches.filter {
            $0.state == "pre" && $0.date > now && (teams.contains($0.home.id) || teams.contains($0.away.id))
        }.sorted { $0.date < $1.date }
        for match in fixtures where !notified.contains(match.id) {
            let due = match.date.addingTimeInterval(-600)
            if due <= now {
                notified.insert(match.id)
                notify(match)
                continue
            }
            let timer = Timer(fire: due, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule(matches, settings: settings, notify: notify) }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
            break
        }
    }
}
