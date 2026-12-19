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

    @Test("advance moves intro to photo and persists it")
    func advanceToPhoto() {
        let store = isolatedStore()
        let id = UUID()
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        #expect(viewModel.advance() == .photo)
        #expect(store.pendingStep(for: id) == .photo)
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

    @Test("location resumes between friends and notifications")
    func resumeLocationAfterFriends() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.friends, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        #expect(viewModel.advance() == .location)
        #expect(store.pendingStep(for: id) == .location)
        let resumed = OnboardingViewModel(userID: id, progress: store)
        #expect(resumed.step == .location)
        #expect(resumed.advance() == .notify)
        #expect(store.pendingStep(for: id) == .notify)
    }

    @Test("advance on notify moves to ready and persists it")
    func advanceFromNotifyToReady() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.notify, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        #expect(viewModel.advance() == .ready)
        #expect(store.pendingStep(for: id) == .ready)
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

    @Test("goBack from notify returns through location to friends")
    func goBackFromNotify() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.notify, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        viewModel.goBack()
        #expect(viewModel.step == .location)
        #expect(store.pendingStep(for: id) == .location)
        viewModel.goBack()
        #expect(viewModel.step == .friends)
        #expect(store.pendingStep(for: id) == .friends)
    }

    @Test("goBack moves photo to intro and persists it")
    func goBackPersists() {
        let store = isolatedStore()
        let id = UUID()
        store.save(.photo, for: id)
        let viewModel = OnboardingViewModel(userID: id, progress: store)
        viewModel.goBack()
        #expect(viewModel.step == .intro)
        #expect(store.pendingStep(for: id) == .intro)
    }

    @Test("goBack on the first step is a no-op")
    func goBackOnFirst() {
        let viewModel = OnboardingViewModel(userID: UUID(), progress: isolatedStore())
        viewModel.goBack()
        #expect(viewModel.step == .intro)
    }
}
