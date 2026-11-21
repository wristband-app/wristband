//
//  OnboardingViewModelTests.swift
//  wristbandTests
//
//  F9-01: resume, advance and finish.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("OnboardingViewModel")
struct OnboardingViewModelTests {

    private func isolatedStore() -> OnboardingProgressStore {
        let name = "OnboardingViewModelTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return OnboardingProgressStore(defaults: defaults)
    }

    @Test("starts at the first step with no flag")
    func startsAtFirst() {
        #expect(OnboardingViewModel(userID: UUID(), progress: isolatedStore()).step == .intro)
    }

    @Test("resumes the stored step")
    func resumes() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.intro, for: id)
        #expect(OnboardingViewModel(userID: id, progress: store).step == .intro)
    }

    @Test("advance on the last step clears the flag and returns nil")
    func advanceFinishes() {
        let store = isolatedStore()
        let id = UUID()
        store.begin(for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store, steps: [.intro])
        #expect(viewModel.advance() == nil)
        #expect(store.pendingStep(for: id) == nil)
    }

    @Test("nil user persists nothing")
    func nilUser() {
        let store = isolatedStore()
        let viewModel = OnboardingViewModel(userID: nil, progress: store, steps: [.intro])
        #expect(viewModel.advance() == nil)
    }

    @Test("empty steps never crash and advance returns nil")
    func emptySteps() {
        #expect(OnboardingViewModel(userID: nil, progress: isolatedStore(), steps: []).advance() == nil)
    }
}
