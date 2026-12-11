import AVFoundation
import Speech

/// Ses tamponunu ses iş parçacığından tanıma isteğine güvenle aktarır.
private final class RequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    func set(_ r: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock(); request = r; lock.unlock()
    }

    func append(_ b: AVAudioPCMBuffer) {
        lock.lock(); let r = request; lock.unlock()
        r?.append(b)
    }
}

/// Mikrofon: ses seviyesi (parıltı) + Mac içinde konuşma tanıma (sesle takip).
/// Ses hiçbir yere kaydedilmez.
@MainActor
final class Voice: ObservableObject {
    @Published private(set) var level: CGFloat = 0
    @Published private(set) var listening = false
    @Published private(set) var problem: String?

    var onWords: (([String]) -> Void)?
    /// Bir tanıma parçası bitti (sonraki parça sıfırdan başlar).
    var onTaskBoundary: (() -> Void)?

    private var engine: AVAudioEngine?
    private let box = RequestBox()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var follow = false
    private var hints: [String] = []
    private var generation = 0
    private var smoothed: CGFloat = 0
    private var taskStartedAt = Date()
    private var quickFailures = 0

    func start(glow: Bool, follow: Bool, locale: Locale, hints: [String]) {
        stop()
        problem = nil
        guard glow || follow else { return }
        self.follow = follow
        self.hints = hints
        generation += 1
        let gen = generation

        Task { @MainActor in
            let micOK = await Voice.micAccess()
            guard gen == self.generation else { return }
            guard micOK else {
                self.problem = L("Mikrofon izni yok")
                return
            }
            if follow {
                let speechOK = await Voice.speechAccess()
                guard gen == self.generation else { return }
                if !speechOK {
                    self.problem = L("Konuşma tanıma izni yok")
                    self.follow = false
                } else if let r = SFSpeechRecognizer(locale: locale), r.isAvailable, r.supportsOnDeviceRecognition {
                    self.recognizer = r
                } else {
                    self.problem = L("Bu dil için Mac içi tanıma yok")
                    self.follow = false
                }
            }
            self.startEngine()
        }
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        box.set(nil)
        if let e = engine {
            e.inputNode.removeTap(onBus: 0)
            e.stop()
        }
        engine = nil
        recognizer = nil
        listening = false
        level = 0
        smoothed = 0
        quickFailures = 0
    }

    private static func micAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    private static func speechAccess() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
        return await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    private func startEngine() {
        let e = AVAudioEngine()
        let input = e.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            problem = L("Mikrofon bulunamadı")
            return
        }
        let box = self.box
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            box.append(buffer)
            let rms = Voice.rms(buffer)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.feed(rms) }
            }
        }
        e.prepare()
        do {
            try e.start()
        } catch {
            input.removeTap(onBus: 0)
            problem = L("Mikrofon açılamadı")
            return
        }
        engine = e
        listening = true
        if follow { startTask() }
    }

    private nonisolated static func rms(_ b: AVAudioPCMBuffer) -> Float {
        guard let ch = b.floatChannelData?[0] else { return 0 }
        let n = Int(b.frameLength)
        guard n > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<n { sum += ch[i] * ch[i] }
        return (sum / Float(n)).squareRoot()
    }

    /// Ses seviyesini 0…1 aralığına çevirir; fısıltı ve uğultuyu eler.
    private func feed(_ rms: Float) {
        guard listening else { return }
        let db = 20 * log10(max(rms, 1e-6))
        var n = CGFloat((db + 52) / 32)
        n = max(0, min(1, n))
        if n < 0.18 { n = 0 }
        if n > smoothed {
            smoothed = smoothed * 0.45 + n * 0.55
        } else {
            smoothed = smoothed * 0.88 + n * 0.12
        }
        let q = (smoothed * 20).rounded() / 20
        if q != level { level = q }
    }

    private func startTask() {
        guard let recognizer, listening, follow else { return }
        task?.cancel()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        req.taskHint = .dictation
        req.addsPunctuation = false
        req.contextualStrings = hints
        box.set(req)
        taskStartedAt = Date()
        let gen = generation

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let words = result?.bestTranscription.segments.map(\.substring) ?? []
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, gen == self.generation else { return }
                    if !words.isEmpty {
                        self.quickFailures = 0
                        self.onWords?(words)
                    }
                    if failed || isFinal { self.taskEnded(failed: failed) }
                }
            }
        }
    }

    private func taskEnded(failed: Bool) {
        guard listening, follow else { return }
        onTaskBoundary?()
        if failed, Date().timeIntervalSince(taskStartedAt) < 1.5 {
            quickFailures += 1
            if quickFailures >= 6 {
                problem = L("Konuşma tanıma başlamadı")
                return
            }
        }
        let gen = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, gen == self.generation else { return }
                self.startTask()
            }
        }
    }
}
