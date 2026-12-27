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
        #expect(OnboardingViewModel(userID: UUID(), progress: isolatedStore()).step == .photo)
    }

    @Test("resumes the stored step")
    func resumes() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.photo, for: id)
        #expect(OnboardingViewModel(userID: id, progress: store).step == .photo)
    }

    @Test("advance on the last step clears the flag and returns nil")
    func advanceFinishes() {
        let store = isolatedStore()
        let id = UUID()
        store.begin(for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store, steps: [.photo])
        #expect(viewModel.advance() == nil)
        #expect(store.pendingStep(for: id) == nil)
    }

    @Test("nil user persists nothing")
    func nilUser() {
        let store = isolatedStore()
        let viewModel = OnboardingViewModel(userID: nil, progress: store, steps: [.photo])
        #expect(viewModel.advance() == nil)
    }

    @Test("empty steps never crash and advance returns nil")
    func emptySteps() {
        #expect(OnboardingViewModel(userID: nil, progress: isolatedStore(), steps: []).advance() == nil)
    }

    @Test("advance on photo moves to artists")
    func advanceFromPhotoToArtists() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.photo, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        #expect(viewModel.step == .photo)
        #expect(viewModel.advance() == .artists)
        #expect(store.pendingStep(for: id) == .artists)
    }

    @Test("friends leads to ready, the last step")
    func advanceFromFriendsToReady() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.friends, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        #expect(viewModel.advance() == .ready)
        #expect(OnboardingViewModel(userID: id, progress: store).step == .ready)
    }

    @Test("advance on ready finishes and clears the flag")
    func advanceFromReadyFinishes() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.ready, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        #expect(viewModel.step == .ready)
        #expect(viewModel.advance() == nil)
        #expect(store.pendingStep(for: id) == nil)
    }

    @Test("goBack moves artists to photo and persists it")
    func goBackPersists() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.artists, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        viewModel.goBack()
        #expect(viewModel.step == .photo)
        #expect(store.pendingStep(for: id) == .photo)
    }

    @Test("goBack on the first step is a no-op")
    func goBackOnFirst() {
        let viewModel = OnboardingViewModel(userID: UUID(), progress: isolatedStore())
        viewModel.goBack()
        #expect(viewModel.step == .photo)
    }
}
