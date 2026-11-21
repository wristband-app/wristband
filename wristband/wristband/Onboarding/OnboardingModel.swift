//
//  OnboardingModel.swift
//  wristband
//
//  F9-01: onboarding step order, progress numbering and the intro slide copy.
//  Copy is verbatim from design/v4/screens/V4Intro1/2/3.dc.html.
//

import Foundation

/// Onboarding steps in flow order. `CaseIterable` order IS the flow order.
/// F9-01 ships `.intro`, F9-02 adds `.photo`, F9-03 adds `.artists`, F9-04 adds `.city`, F9-05 adds `.friends`, F9-06 adds `.notify`, F9-07 adds `.ready`. Later tickets insert their case in this order:
/// intro (F9-01), photo (F9-02, bar 2), artists (F9-03, bar 3), city (F9-04, bar 4),
/// friends (F9-05, bar 5), notify (F9-06, bar 6), ready (F9-07, no bar).
enum OnboardingStep: String, CaseIterable, Sendable {
    case intro, photo, artists, city, friends, notify, ready

    /// Position on the 6-step progress bar, or nil when the step shows no bar.
    var progressPosition: Int? {
        switch self {
        case .intro, .ready: nil
        case .photo: 2
        case .artists: 3
        case .city: 4
        case .friends: 5
        case .notify: 6
        }
    }
}

/// One source of truth for "Step N of 6". Username is step 1 (A09).
enum OnboardingProgress {
    static let totalSteps = 6
    static let usernamePosition = 1
}

/// The three intro slides (A01-A03).
enum IntroSlide: Int, CaseIterable, Identifiable {
    case wristband, rank, friends

    var id: Int { rawValue }

    /// Headline with the designed line break.
    var headline: String {
        switch self {
        case .wristband: "Every show\nbecomes a wristband."
        case .rank: "Rate it.\nRank it."
        case .friends: "See who\nwas there."
        }
    }

    /// Headline without hard breaks, for VoiceOver and Accessibility Dynamic Type sizes.
    var headlineSpoken: String { headline.replacingOccurrences(of: "\n", with: " ") }

    var body: String {
        switch self {
        case .wristband: "Log a concert you were at and it turns into a wristband you keep. One for every night."
        case .rank: "Give each show a score out of ten. My Shows keeps them in order, best night first."
        case .friends: "Follow friends to see the shows they went to and what they thought. Tap \"I was there too\" to add yours."
        }
    }

    var ctaTitle: String { self == .friends ? "Get started" : "Continue" }
}
