//
//  OnboardingModelTests.swift
//  wristbandTests
//
//  F9-01: step order, progress numbering and intro copy.
//

import Testing
@testable import wristband

@Suite("Onboarding model")
struct OnboardingModelTests {

    @Test("F9-01 ships the intro step only, with no 6-step bar position")
    func steps() {
        #expect(OnboardingStep.allCases == [.intro])
        #expect(OnboardingStep.intro.progressPosition == nil)
    }

    @Test("progress numbering")
    func progress() {
        #expect(OnboardingProgress.totalSteps == 6)
        #expect(OnboardingProgress.usernamePosition == 1)
    }

    @Test("three slides, CTAs and spoken headlines")
    func slides() {
        #expect(IntroSlide.allCases.count == 3)
        #expect(IntroSlide.allCases.map(\.ctaTitle) == ["Continue", "Continue", "Get started"])
        #expect(IntroSlide.allCases.allSatisfy { !$0.headlineSpoken.contains("\n") })
        #expect(IntroSlide.rank.headlineSpoken == "Rate it. Rank it.")
    }
}
