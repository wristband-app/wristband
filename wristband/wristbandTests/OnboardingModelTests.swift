//
//  OnboardingModelTests.swift
//  wristbandTests
//
//  Step order, progress numbering and steps stored by older builds.
//

import Testing
@testable import wristband

@Suite("Onboarding model")
struct OnboardingModelTests {

    @Test("order and progress positions, username first")
    func steps() {
        #expect(OnboardingStep.allCases == [.photo, .artists, .city, .friends, .ready])
        #expect(OnboardingStep.allCases.map(\.progressPosition) == [2, 3, 4, 5, 6])
        #expect(OnboardingProgress.usernamePosition == 1)
        #expect(OnboardingProgress.totalSteps == 6)
    }

    @Test("a step that no longer exists resumes at the one after it")
    func storedSteps() {
        #expect(OnboardingStep(stored: "intro") == .photo)
        #expect(OnboardingStep(stored: "location") == .ready)
        #expect(OnboardingStep(stored: "notify") == .ready)
        #expect(OnboardingStep(stored: "city") == .city)
        #expect(OnboardingStep(stored: "later") == nil)
    }
}
