import AppKit
import NaturalLanguage
import QuartzCore

/// Teleprompter motoru: sabit hızlı kaydırma ya da sesle takip.
@MainActor
final class Prompter: ObservableObject {
    @Published private(set) var active = false
    @Published private(set) var userPaused = false
    @Published var hoverPaused = false
    @Published private(set) var countdown = 0
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var finished = false
    @Published private(set) var following = false
    @Published private(set) var title = ""
    /// Konuşma koçu: dakikadaki kelime ve dolgu ("ee", "şey") sayısı.
    @Published private(set) var wpm = 0
    @Published private(set) var fillers = 0
    private var fillerDone = 0
    private var fillerCurrent = 0
    private var samples: [(t: Double, c: Int)] = []
    private var activeFillers: Set<String> = []
    static let fillerWords: Set<String> = ["e", "ee", "eee", "eeee", "ii", "iii", "iiii", "hmm", "hm", "mm", "sey", "yani", "hani", "um", "uh", "uhm", "erm"]

    /// Takip açık/kapalı değiştiğinde mikrofonu yeniden kurmak için.
    var onFollowChange: (() -> Void)?

    private let store: Store
    private weak var view: PrompterTextView?
    private(set) var text = ""
    private var matcher = ScriptMatcher(text: "")
    private var offset: CGFloat = 0
    private var target: CGFloat = 0
    private var timer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var countdownAcc: Double = 0
    private var elapsed: Double = 0

    init(store: Store) {
        self.store = store
    }

    var isScrolling: Bool {
        active && !userPaused && countdown == 0 && !finished && (following || !hoverPaused)
    }

    // MARK: Görünüm

    func attach(_ v: PrompterTextView) {
        view = v
        configureView()
        v.offset = offset
        v.readUpTo = following ? matcher.readUpTo : 0
    }

    func configureView() {
        let s = store.settings
        view?.configure(text: text, fontSize: s.yaziBoyu, color: NSColor(hex: s.yaziRengi))
    }

    // MARK: Akış

    func start(_ script: Script) {
        // Boş satırlar tek paragraf aralığına iner; aralığı görünüm verir.
        let body = script.body
            .replacingOccurrences(of: "\n[ \t]*(\n[ \t]*)+", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        text = body
        title = script.title
        matcher = ScriptMatcher(text: body)
        offset = 0
        target = 0
        finished = false
        userPaused = false
        hoverPaused = false
        elapsed = 0
        elapsedSeconds = 0
        countdown = max(0, store.settings.geriSayim)
        countdownAcc = 0
        following = store.settings.sesleTakip
        wpm = 0
        fillers = 0
        fillerDone = 0
        fillerCurrent = 0
        samples = []
        // Metnin kendisinde geçen "yani", "şey" gibi kelimeler dolgu sayılmasın.
        activeFillers = Self.fillerWords.subtracting(matcher.words)
        active = true
        configureView()
        view?.offset = 0
        view?.readUpTo = 0
        startTimer()
    }

    func stop() {
        active = false
        finished = false
        countdown = 0
        timer?.invalidate()
        timer = nil
    }

    func togglePause() {
        guard active else { return }
        if finished {
            restart()
            return
        }
        userPaused.toggle()
    }

    func restart() {
        offset = 0
        target = 0
        matcher.reset()
        view?.readUpTo = 0
        view?.offset = 0
        finished = false
        userPaused = false
    }

    func setFollowing(_ on: Bool) {
        store.settings.sesleTakip = on
        guard active, on != following else { return }
        following = on
        if on {
            // Takip, ekranda görünen ilk satırdan başlasın.
            if let v = view {
                matcher.jump(toChar: v.charIndex(atY: offset))
                target = offset
            }
        } else {
            view?.readUpTo = 0
        }
        finished = false
        onFollowChange?()
    }

    /// Ok tuşları: satır satır (sabit hızda) ya da birkaç kelime (sesle takipte).
    func nudge(_ lines: Int) {
        guard active, let v = view else { return }
        finished = false
        if following {
            matcher.move(by: lines * 6)
            updateFollowTarget()
            offset = target
            v.offset = offset
        } else {
            offset = clampOffset(offset + CGFloat(lines) * v.lineHeight)
            v.offset = offset
        }
    }

    func changeSpeed(_ delta: Double) {
        store.settings.hiz = max(8, min(220, store.settings.hiz + delta))
    }

    // MARK: Ses

    /// Tanınan cümlenin kelimeleri (son parça yeterli).
    func hear(_ words: [String]) {
        guard active, following, countdown == 0, !userPaused else { return }
        let f = words.reduce(0) { $0 + (activeFillers.contains(ScriptMatcher.normalize($1)) ? 1 : 0) }
        if f != fillerCurrent {
            fillerCurrent = f
            fillers = fillerDone + fillerCurrent
        }
        if matcher.advance(spoken: words) {
            updateFollowTarget()
            if matcher.isAtEnd { finished = true }
        }
    }

    func taskBoundary() {
        fillerDone += fillerCurrent
        fillerCurrent = 0
    }

    /// Sona gelindiğinde ortalama hız.
    var averageWPM: Int {
        guard elapsed > 5 else { return 0 }
        return Int(Double(matcher.cursor) / (elapsed / 60))
    }

    private func sampleSpeed() {
        guard following else { return }
        samples.append((elapsed, matcher.cursor))
        samples.removeAll { elapsed - $0.t > 20 }
        if let first = samples.first, elapsed - first.t >= 5 {
            let v = Int(Double(matcher.cursor - first.c) / ((elapsed - first.t) / 60))
            if v != wpm { wpm = v }
        }
    }

    var speechLocale: Locale {
        let pref = store.settings.dil
        if pref != "otomatik" { return Locale(identifier: pref) }
        let r = NLLanguageRecognizer()
        r.processString(String(text.prefix(2000)))
        switch r.dominantLanguage {
        case .turkish?: return Locale(identifier: "tr-TR")
        case .english?: return Locale(identifier: "en-US")
        case .german?: return Locale(identifier: "de-DE")
        case .french?: return Locale(identifier: "fr-FR")
        case .spanish?: return Locale(identifier: "es-ES")
        case .italian?: return Locale(identifier: "it-IT")
        case let l?: return Locale(identifier: l.rawValue)
        case nil: return Locale.current
        }
    }

    var hintWords: [String] { matcher.hintWords }

    private func updateFollowTarget() {
        guard let v = view else { return }
        v.readUpTo = matcher.readUpTo
        let y = v.y(ofChar: matcher.nextCharIndex)
        // Okunan satır görünür alanın ikinci satırında dursun.
        target = clampOffset(y - v.lineHeight)
    }

    // MARK: Zamanlayıcı

    private func startTimer() {
        timer?.invalidate()
        lastTick = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func clampOffset(_ o: CGFloat) -> CGFloat {
        guard let v = view else { return max(0, o) }
        let maxOffset = max(0, v.contentHeight - v.lineHeight)
        return max(0, min(o, maxOffset))
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTick, 0.1)
        lastTick = now
        guard active else { return }

        if countdown > 0 {
            if !userPaused {
                countdownAcc += dt
                if countdownAcc >= 1 {
                    countdownAcc -= 1
                    countdown -= 1
                }
            }
            return
        }
        guard let v = view else { return }

        if following {
            if !userPaused {
                let k = CGFloat(min(1, dt * 5))
                offset += (target - offset) * k
                if abs(target - offset) < 0.3 { offset = target }
            }
        } else if isScrolling {
            let maxOffset = max(0, v.contentHeight - v.lineHeight)
            offset += CGFloat(store.settings.hiz * dt)
            if offset >= maxOffset {
                offset = maxOffset
                finished = true
            }
        }
        v.offset = offset

        if active && !userPaused && !finished && (following || !hoverPaused) {
            elapsed += dt
            let s = Int(elapsed)
            if s != elapsedSeconds {
                elapsedSeconds = s
                sampleSpeed()
            }
        }
    }
}

// MARK: - Konuşmayı metinde bulma

/// Söylenen son kelimeleri metindeki kelimelerle hizalayıp nerede kalındığını bulur.
struct ScriptMatcher {
    private(set) var words: [String] = []
    private(set) var ranges: [NSRange] = []
    /// Sıradaki okunacak kelimenin sırası.
    private(set) var cursor = 0

    init(text: String) {
        let ns = text as NSString
        var w: [String] = []
        var r: [NSRange] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byWords) { sub, range, _, _ in
            guard let sub else { return }
            let n = ScriptMatcher.normalize(sub)
            if !n.isEmpty {
                w.append(n)
                r.append(range)
            }
        }
        words = w
        ranges = r
    }

    var isAtEnd: Bool { !words.isEmpty && cursor >= words.count }

    var readUpTo: Int {
        guard cursor > 0, cursor - 1 < ranges.count else { return 0 }
        let r = ranges[cursor - 1]
        return r.location + r.length
    }

    var nextCharIndex: Int {
        guard !ranges.isEmpty else { return 0 }
        return ranges[min(cursor, ranges.count - 1)].location
    }

    var hintWords: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for w in words where w.count >= 4 && !seen.contains(w) {
            seen.insert(w)
            out.append(w)
            if out.count >= 100 { break }
        }
        return out
    }

    mutating func reset() { cursor = 0 }

    mutating func move(by n: Int) {
        cursor = max(0, min(words.count, cursor + n))
    }

    mutating func jump(toChar c: Int) {
        cursor = ranges.firstIndex { $0.location + $0.length > c } ?? words.count
    }

    /// İlerlediyse `true`.
    mutating func advance(spoken raw: [String]) -> Bool {
        let spoken = raw.map(ScriptMatcher.normalize).filter { !$0.isEmpty }
        let tail = Array(spoken.suffix(5))
        guard !tail.isEmpty, !words.isEmpty else { return false }

        let lo = max(0, cursor - 3)
        let hi = min(words.count - 1, cursor + 28)
        guard lo <= hi else { return false }

        var best = -1
        var bestScore = 0.0
        for i in lo...hi {
            var score = 0.0
            for k in 0..<tail.count {
                let wi = i - k
                if wi < 0 { break }
                let s = ScriptMatcher.similarity(tail[tail.count - 1 - k], words[wi])
                score += s
            }
            // İmlecin yakınındaki eşleşmeyi tercih et.
            score -= Double(abs(i - cursor)) * 0.025
            if score > bestScore {
                bestScore = score
                best = i
            }
        }

        let needed: Double = tail.count >= 3 ? 1.7 : 0.85
        guard best >= 0, bestScore >= needed else { return false }
        // Tek kelimelik kısa eşleşme ileriye uzak sıçramasın.
        if tail.count < 3, best > cursor + 4 { return false }

        let newCursor = best + 1
        guard newCursor > cursor else { return false }
        cursor = newCursor
        return true
    }

    static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let la = a.count, lb = b.count
        if min(la, lb) >= 4, a.hasPrefix(String(b.prefix(4))) && b.hasPrefix(String(a.prefix(4))) { return 0.8 }
        if max(la, lb) >= 4, levenshtein(a, b) <= 1 { return 0.8 }
        return 0
    }

    static func normalize(_ s: String) -> String {
        let tr = Locale(identifier: "tr")
        let lower = s.lowercased(with: tr).replacingOccurrences(of: "ı", with: "i")
        let folded = lower.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: tr)
        return String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    static func levenshtein(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var prev = Array(0...y.count)
        var cur = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            cur[0] = i
            for j in 1...y.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            swap(&prev, &cur)
        }
        return prev[y.count]
    }
}
