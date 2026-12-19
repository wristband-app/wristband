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

    @Test("Onboarding order and progress positions")
    func steps() {
        #expect(OnboardingStep.allCases == [.intro, .photo, .artists, .city, .friends, .location, .notify, .ready])
        #expect(OnboardingStep.intro.progressPosition == nil)
        #expect(OnboardingStep.photo.progressPosition == 2)
        #expect(OnboardingStep.artists.progressPosition == 3)
        #expect(OnboardingStep.city.progressPosition == 4)
        #expect(OnboardingStep.friends.progressPosition == 5)
        #expect(OnboardingStep.location.progressPosition == 6)
        #expect(OnboardingStep.notify.progressPosition == 7)
        #expect(OnboardingStep.ready.progressPosition == nil)
    }

    @Test("progress numbering")
    func progress() {
        #expect(OnboardingProgress.totalSteps == 7)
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
