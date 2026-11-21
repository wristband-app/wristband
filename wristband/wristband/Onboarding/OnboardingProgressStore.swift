//
//  OnboardingProgressStore.swift
//  wristband
//
//  F9-01: per-user local "pending onboarding step" flag. Written only when a
//  username is saved in this app, so existing accounts never have one.
//  Kept on sign-out; cleared on finish and by AccountDataReset.
//

import Foundation

nonisolated struct OnboardingProgressStore {

    static let keyPrefix = "wb.onboarding.pendingStep.v1."

    var defaults: UserDefaults = .standard

    private func key(for userID: UUID) -> String {
        Self.keyPrefix + userID.uuidString.lowercased()
    }

    /// The step the user still has to do, or nil when not onboarding.
    /// An unknown stored value (a later build's step) resolves to the first step.
    func pendingStep(for userID: UUID) -> OnboardingStep? {
        guard let raw = defaults.string(forKey: key(for: userID)) else { return nil }
        return OnboardingStep(rawValue: raw) ?? OnboardingStep.allCases.first
    }

    func begin(for userID: UUID) {
        guard let first = OnboardingStep.allCases.first else { return }
        save(first, for: userID)
    }

    func save(_ step: OnboardingStep, for userID: UUID) {
        defaults.set(step.rawValue, forKey: key(for: userID))
    }

    func finish(for userID: UUID) {
        defaults.removeObject(forKey: key(for: userID))
    }
}
