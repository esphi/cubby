/// Tanıtımın akışı. Pencereler, ayarlar ve gecikmeler bu yapıdan bağımsızdır.
struct OnboardingFlow: Equatable {
    enum Step: Int, CaseIterable {
        case language = 1, hover, shelf, clipboard, activity, permissions, shortcuts
    }

    enum Stage: Equatable {
        case opening
        case coaching(Step, confirmed: Bool)
        case celebration
        case finished
    }

    enum Event {
        case openingEnded, begin, panelOpened, fileAdded, textCopied, focusStarted
        case skip, ready, feedbackEnded, celebrationEnded, close
    }

    private(set) var stage: Stage

    init(startAt: Step? = nil) {
        stage = startAt.map { .coaching($0, confirmed: false) } ?? .opening
    }

    static func requestedStep(in arguments: [String]) -> Step? {
        guard let flag = arguments.firstIndex(of: "--test-tanitim"), flag + 1 < arguments.count,
              let number = Int(arguments[flag + 1]) else { return nil }
        return Step(rawValue: number)
    }

    mutating func handle(_ event: Event) {
        switch (stage, event) {
        case (_, .close), (.celebration, .celebrationEnded):
            stage = .finished
        case (.opening, .openingEnded):
            stage = .coaching(.language, confirmed: false)
        case (.coaching(.language, false), .begin),
             (.coaching(.hover, false), .panelOpened),
             (.coaching(.shelf, false), .fileAdded),
             (.coaching(.clipboard, false), .textCopied),
             (.coaching(.activity, false), .focusStarted):
            if case let .coaching(step, _) = stage { stage = .coaching(step, confirmed: true) }
        case (.coaching(.shortcuts, false), .ready):
            stage = .celebration
        case (.coaching(let step, true), .feedbackEnded), (.coaching(let step, false), .skip):
            if let next = Step(rawValue: step.rawValue + 1) {
                stage = .coaching(next, confirmed: false)
            }
        default:
            break
        }
    }
}
