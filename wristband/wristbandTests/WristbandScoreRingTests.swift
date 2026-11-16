//
//  WristbandScoreRingTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-02 score-ring suppression acceptance criteria.
//  Spec: .pipeline/f1-welcome/spec.md AC-4, AC-14
//
//  Verifies the pure static helper WristbandView.showsScoreRing(variant:score:).
//  Pure function — no SwiftUI host needed.
//

import Testing
@testable import wristband

@MainActor
@Suite("WristbandView score ring suppression")
struct WristbandScoreRingTests {

    // MARK: - nil score (ring must be hidden regardless of variant)

    @Test(".yours with score=nil hides the score ring")
    func yoursWithNilScoreHidesRing() {
        #expect(
            WristbandView.showsScoreRing(variant: .yours, score: nil) == false,
            "Expected false: .yours + nil should hide ring (AC-4)"
        )
    }

    @Test(".friend with score=nil hides the score ring")
    func friendWithNilScoreHidesRing() {
        #expect(
            WristbandView.showsScoreRing(variant: .friend(ownerFirstName: "Sam"), score: nil) == false,
            "Expected false: .friend + nil should hide ring (AC-4)"
        )
    }

    @Test(".notLogged with score=nil hides the score ring")
    func notLoggedWithNilScoreHidesRing() {
        #expect(
            WristbandView.showsScoreRing(variant: .notLogged, score: nil) == false,
            "Expected false: .notLogged + nil should hide ring (pre-existing behavior)"
        )
    }

    // MARK: - Non-nil score

    @Test(".yours with a score shows the ring")
    func yoursWithScoreShowsRing() {
        #expect(
            WristbandView.showsScoreRing(variant: .yours, score: 7) == true,
            "Expected true: .yours + score 7 should show ring"
        )
    }

    @Test(".friend with a score shows the ring")
    func friendWithScoreShowsRing() {
        #expect(
            WristbandView.showsScoreRing(variant: .friend(ownerFirstName: "Sam"), score: 9) == true,
            "Expected true: .friend + score 9 should show ring"
        )
    }

    @Test(".notLogged never shows the ring even with a score")
    func notLoggedWithScoreHidesRing() {
        #expect(
            WristbandView.showsScoreRing(variant: .notLogged, score: 8) == false,
            "Expected false: .notLogged always hides ring regardless of score"
        )
    }
}
