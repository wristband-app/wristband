//
//  OnboardingModel.swift
//  wristband
//
//  Onboarding step order and progress numbering.
//

import Foundation

/// Onboarding steps in flow order. `CaseIterable` order IS the flow order.
enum OnboardingStep: String, CaseIterable, Sendable {
    case photo, artists, city, friends, ready

    /// Reads a stored step. Older builds had three more; someone who stopped on one carries on
    /// from the step that follows it instead of starting over.
    init?(stored raw: String) {
        switch raw {
        case "intro": self = .photo
        case "location", "notify": self = .ready
        default: self.init(rawValue: raw)
        }
    }

    /// Position on the progress bar. Username is step 1.
    var progressPosition: Int {
        (Self.allCases.firstIndex(of: self) ?? 0) + OnboardingProgress.usernamePosition + 1
    }
}

enum OnboardingProgress {
    static let usernamePosition = 1
    static let totalSteps = OnboardingStep.allCases.count + usernamePosition
}
