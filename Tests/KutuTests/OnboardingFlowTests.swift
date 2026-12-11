import Testing
@testable import Kutu

@Test func onboardingFollowsPracticeEventsInOrder() {
    var flow = OnboardingFlow()
    #expect(flow.stage == .opening)
    flow.handle(.fileAdded)
    #expect(flow.stage == .opening)
    flow.handle(.openingEnded)

    let steps: [(OnboardingFlow.Step, OnboardingFlow.Event)] = [
        (.language, .begin), (.hover, .panelOpened), (.shelf, .fileAdded),
        (.clipboard, .textCopied), (.activity, .focusStarted)
    ]
    for (step, event) in steps {
        #expect(flow.stage == .coaching(step, confirmed: false))
        flow.handle(.feedbackEnded)
        #expect(flow.stage == .coaching(step, confirmed: false))
        flow.handle(event)
        flow.handle(event)
        flow.handle(.skip)
        #expect(flow.stage == .coaching(step, confirmed: true))
        flow.handle(.feedbackEnded)
    }
    #expect(flow.stage == .coaching(.permissions, confirmed: false))
    flow.handle(.skip)
    #expect(flow.stage == .coaching(.shortcuts, confirmed: false))
    flow.handle(.ready)
    #expect(flow.stage == .celebration)
    flow.handle(.celebrationEnded)
    #expect(flow.stage == .finished)
}

@Test func onboardingIgnoresWrongEventsAndCanSkipPractice() {
    var flow = OnboardingFlow(startAt: .shelf)
    flow.handle(.panelOpened)
    flow.handle(.textCopied)
    #expect(flow.stage == .coaching(.shelf, confirmed: false))
    flow.handle(.skip)
    #expect(flow.stage == .coaching(.clipboard, confirmed: false))
    flow.handle(.fileAdded)
    #expect(flow.stage == .coaching(.clipboard, confirmed: false))
    flow.handle(.skip)
    #expect(flow.stage == .coaching(.activity, confirmed: false))
    flow.handle(.skip)
    #expect(flow.stage == .coaching(.permissions, confirmed: false))
}

@Test func onboardingClosesFromEveryStage() {
    let flows = [OnboardingFlow()] + OnboardingFlow.Step.allCases.map { OnboardingFlow(startAt: $0) }
    for var flow in flows {
        flow.handle(.close)
        flow.handle(.openingEnded)
        flow.handle(.feedbackEnded)
        #expect(flow.stage == .finished)
    }

    var confirmed = OnboardingFlow(startAt: .shelf)
    confirmed.handle(.fileAdded)
    confirmed.handle(.close)
    confirmed.handle(.feedbackEnded)
    #expect(confirmed.stage == .finished)

    var celebration = OnboardingFlow(startAt: .shortcuts)
    celebration.handle(.ready)
    celebration.handle(.close)
    celebration.handle(.celebrationEnded)
    #expect(celebration.stage == .finished)
}

@Test func onboardingAcceptsNumberedTestSteps() {
    for step in OnboardingFlow.Step.allCases {
        #expect(OnboardingFlow.requestedStep(in: ["Cubby", "--test-tanitim", String(step.rawValue)]) == step)
    }
    for args in [[], ["--test-tanitim"], ["--test-tanitim", "0"], ["--test-tanitim", "8"], ["--test-tanitim", "pano"]] {
        #expect(OnboardingFlow.requestedStep(in: args) == nil)
    }
}
