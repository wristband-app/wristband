//
//  OnboardingViewModel.swift
//  wristband
//
//  F9-01: current onboarding step, advance and resume. Skip is `advance()` without
//  saving that step's data; the step view owns its own writes.
//

import Foundation
import Observation

@MainActor
@Observable
final class OnboardingViewModel {

    private(set) var step: OnboardingStep

    let userID: UUID?
    private let progress: OnboardingProgressStore
    private let steps: [OnboardingStep]

    /// Starts at the stored pending step when it is in `steps`, else at the first step.
    init(userID: UUID?, progress: OnboardingProgressStore,
         steps: [OnboardingStep] = OnboardingStep.allCases) {
        self.userID = userID
        self.progress = progress
        self.steps = steps
        let stored = userID.flatMap { progress.pendingStep(for: $0) }
        // `steps` is never empty in production; `.intro` backs the impossible empty case.
        step = stored.flatMap { steps.contains($0) ? $0 : nil } ?? steps.first ?? .intro
    }

    /// Moves to the next step and persists it. On the last step clears the flag and
    /// returns nil (the view then calls `router.finishOnboarding()`).
    @discardableResult
    func advance() -> OnboardingStep? {
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else {
            if let userID { progress.finish(for: userID) }
            return nil
        }
        let next = steps[index + 1]
        step = next
        if let userID { progress.save(next, for: userID) }
        return next
    }

    /// Moves to the previous step and persists it. No-op on the first step.
    func goBack() {
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        let previous = steps[index - 1]
        step = previous
        if let userID { progress.save(previous, for: userID) }
    }
}
