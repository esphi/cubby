import Foundation

/// Sesli not: konuştukça metne çevirir, biten parçaları önizlemeye yollar.
@MainActor
final class Dictation: ObservableObject {
    let voice = Voice()
    @Published private(set) var active = false
    @Published private(set) var partial = ""

    var onCommit: ((String) -> Void)?
    private var current: [String] = []

    init() {
        voice.onWords = { [weak self] w in
            self?.current = w
            self?.partial = w.joined(separator: " ")
        }
        voice.onTaskBoundary = { [weak self] in self?.commit() }
    }

    func toggle(language: String) {
        active ? stop() : start(language: language)
    }

    func start(language: String) {
        let id: String
        if language != "otomatik" {
            id = language
        } else {
            id = Locale.current.language.languageCode?.identifier == "en" ? "en-US" : "tr-TR"
        }
        active = true
        voice.start(glow: false, follow: true, locale: Locale(identifier: id), hints: [])
    }

    func stop() {
        commit()
        voice.stop()
        active = false
    }

    private func commit() {
        guard !current.isEmpty else { return }
        var text = current.joined(separator: " ")
        if let f = text.first { text.replaceSubrange(text.startIndex...text.startIndex, with: String(f).uppercased()) }
        onCommit?(text)
        current = []
        partial = ""
    }
}
