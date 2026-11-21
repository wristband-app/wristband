//
//  OnboardingProgressStoreTests.swift
//  wristbandTests
//
//  F9-01: per-user pending onboarding step flag.
//

import Testing
import Foundation
@testable import wristband

@Suite("OnboardingProgressStore")
struct OnboardingProgressStoreTests {

    private func isolatedDefaults() -> UserDefaults {
        let name = "OnboardingProgressStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("no pending step by default")
    func nilByDefault() {
        #expect(OnboardingProgressStore(defaults: isolatedDefaults()).pendingStep(for: UUID()) == nil)
    }

    @Test("begin stores the first step")
    func beginStoresFirst() {
        let store = OnboardingProgressStore(defaults: isolatedDefaults())
        let id = UUID()
        store.begin(for: id)
        #expect(store.pendingStep(for: id) == .intro)
    }

    @Test("finish removes the flag")
    func finishRemoves() {
        let store = OnboardingProgressStore(defaults: isolatedDefaults())
        let id = UUID()
        store.save(.intro, for: id)
        store.finish(for: id)
        #expect(store.pendingStep(for: id) == nil)
    }

    @Test("users are isolated")
    func usersIsolated() {
        let store = OnboardingProgressStore(defaults: isolatedDefaults())
        let first = UUID(), second = UUID()
        store.begin(for: first)
        #expect(store.pendingStep(for: second) == nil)
    }

    @Test("unknown stored value resolves to the first step")
    func unknownRawValue() {
        let defaults = isolatedDefaults()
        let id = UUID()
        defaults.set("someFutureStep", forKey: OnboardingProgressStore.keyPrefix + id.uuidString.lowercased())
        #expect(OnboardingProgressStore(defaults: defaults).pendingStep(for: id) == .intro)
    }

    @Test("key uses the documented prefix and lowercased id")
    func keyFormat() {
        let defaults = isolatedDefaults()
        let id = UUID()
        OnboardingProgressStore(defaults: defaults).begin(for: id)
        #expect(defaults.string(forKey: "wb.onboarding.pendingStep.v1." + id.uuidString.lowercased()) == "intro")
    }
}
