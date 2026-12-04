//
//  ExplorePanelLayoutTests.swift
//  wristbandTests
//
//  Pure geometry for the Explore bottom panel (issue #155).
//

import Testing
import CoreGraphics
@testable import wristband

@Suite("ExplorePanelLayout")
struct ExplorePanelLayoutTests {

    // Safe-area height 700, a 60pt search band: full = 700 - 60 - 8 = 632, middle = 315.
    private let layout = ExplorePanelLayout(availableHeight: 700, searchBandHeight: 60, scaledPeek: 96)

    @Test func heightsComeFromTheAvailableHeight() {
        #expect(layout.full == 632)
        #expect(layout.middle == 315)
        #expect(layout.peek == 96)
    }

    @Test func peekAndMiddleAreClampedOnSmallScreensAndLargeType() {
        let large = ExplorePanelLayout(availableHeight: 700, searchBandHeight: 60, scaledPeek: 900)
        #expect(large.peek == large.middle)
        let tiny = ExplorePanelLayout(availableHeight: 100, searchBandHeight: 90, scaledPeek: 96)
        #expect(tiny.peek <= tiny.middle)
        #expect(tiny.middle <= tiny.full)
    }

    @Test func dragInsideTheRangeFollowsTheFinger() {
        #expect(layout.height(for: .middle, dragTranslation: 50) == 265)
        #expect(layout.height(for: .middle, dragTranslation: -50) == 365)
    }

    @Test func dragPastTheEndsRubberBandsAndGrowsMonotonically() {
        let small = layout.height(for: .full, dragTranslation: -50)
        let large = layout.height(for: .full, dragTranslation: -500)
        #expect(small > layout.full && small < layout.full + 50)
        #expect(large > small && large < layout.full + 500)
        let below = layout.height(for: .peek, dragTranslation: 50)
        #expect(below < layout.peek && below > layout.peek - 50)
    }

    @Test func aSmallDragSnapsBack() {
        #expect(layout.detent(from: .middle, predictedEndTranslation: 20) == .middle)
        #expect(layout.detent(from: .middle, predictedEndTranslation: -20) == .middle)
    }

    @Test func aSlowDragPastTheMidpointGoesToTheNeighbour() {
        // middle 315 -> full 632: midpoint 473.5, so -170 projects to 485.
        #expect(layout.detent(from: .middle, predictedEndTranslation: -170) == .full)
        #expect(layout.detent(from: .middle, predictedEndTranslation: 120) == .peek)
    }

    @Test func aFlickFromPeekCanReachFullAndTheProjectionIsClamped() {
        #expect(layout.detent(from: .peek, predictedEndTranslation: -800) == .full)
        #expect(layout.detent(from: .full, predictedEndTranslation: 5000) == .peek)
        #expect(layout.detent(from: .full, predictedEndTranslation: -5000) == .full)
    }

    @Test func flickStartsAbove500PointsPerSecond() {
        #expect(!ExplorePanelLayout.usesFlick(velocity: 499))
        #expect(ExplorePanelLayout.usesFlick(velocity: 501))
        #expect(ExplorePanelLayout.usesFlick(velocity: -501))
    }

    @Test func fullProgressRunsFromMiddleToFull() {
        #expect(layout.fullProgress(height: layout.peek) == 0)
        #expect(layout.fullProgress(height: layout.middle) == 0)
        #expect(layout.fullProgress(height: layout.full) == 1)
        #expect(layout.fullProgress(height: layout.full + 40) == 1)
        let half = layout.fullProgress(height: (layout.middle + layout.full) / 2)
        #expect(abs(half - 0.5) < 0.0001)
    }

    @Test func dragFromAnArbitraryHeightFollowsTheFingerAndRubberBands() {
        #expect(layout.height(fromHeight: 400, dragTranslation: 50) == 350)
        #expect(layout.height(fromHeight: layout.full, dragTranslation: -500) > layout.full)
        #expect(layout.height(fromHeight: layout.full, dragTranslation: -500) < layout.full + 500)
        #expect(layout.height(fromHeight: layout.peek, dragTranslation: 500) < layout.peek)
        #expect(layout.height(fromHeight: layout.middle, dragTranslation: 50) == layout.height(for: .middle, dragTranslation: 50))
    }

    @Test func releaseFromAnArbitraryHeightSnapsToTheNearestDetent() {
        // 500 is nearest full (632), not middle (315).
        #expect(layout.detent(fromHeight: 500, predictedEndTranslation: 0) == .full)
        #expect(layout.detent(fromHeight: 250, predictedEndTranslation: 0) == .middle)
        #expect(layout.detent(fromHeight: 120, predictedEndTranslation: 0) == .peek)
    }

    @Test func keyboardLiftIsZeroWhenTheKeyboardIsBelowTheContent() {
        #expect(ExplorePanelLayout.keyboardLift(contentMaxY: 760, keyboardMinY: 852) == 0)
    }

    @Test func keyboardLiftIsTheOverlap() {
        #expect(ExplorePanelLayout.keyboardLift(contentMaxY: 760, keyboardMinY: 560) == 200)
    }

    @Test func maxHeightClampsFullButNotBelowPeek() {
        #expect(layout.maxHeight(keyboardLift: 0) == 632)
        #expect(layout.maxHeight(keyboardLift: 200) == 432)
        #expect(layout.maxHeight(keyboardLift: 900) == layout.peek)
    }
}

@Suite("SearchCardLayout")
struct SearchCardLayoutTests {

    // Device numbers (402 x 874 phone, measured on the simulator): the card's top is 130 (62 safe area + 68), the
    // region ends at 840 without the keyboard, and the keyboard's top is 546 with it.

    @Test func maxHeightIsCappedAt420() {
        #expect(SearchCardLayout.maxHeight(cardTop: 130, regionBottom: 840, keyboardTop: nil) == 420)
    }

    @Test func withTheKeyboardTheCardStopsTwelveAboveIt() {
        #expect(SearchCardLayout.maxHeight(cardTop: 130, regionBottom: 840, keyboardTop: 546) == 404)
        // Explore resized for the keyboard: the region already ends at the keyboard's top.
        #expect(SearchCardLayout.maxHeight(cardTop: 130, regionBottom: 546, keyboardTop: 546) == 404)
    }

    @Test func maxHeightNeverDropsBelowOneRow() {
        #expect(SearchCardLayout.maxHeight(cardTop: 130, regionBottom: 840, keyboardTop: 160) == Spacing.touchTarget)
    }

    @Test func maxHeightLeavesAQuarterOfTheMapInLandscape() {
        #expect(SearchCardLayout.maxHeight(cardTop: 100, regionBottom: 370, keyboardTop: nil) == 202.5)
    }

    @Test func topIsTwelveBelowTheBar() {
        #expect(SearchCardLayout.top(barHeight: 48) == 68)
    }

    @Test func theCardIsSixteenFromTheSides() {
        #expect(SearchCardLayout.sideInset == 16)
    }
}

@Suite("ExploreTabBarInset")
struct ExploreTabBarInsetTests {

    @Test func tabBarCompensationIsTheLostInsetAndNeverNegative() {
        #expect(ExploreTabBarInset.compensation(stable: 83, live: 34) == 49)
        #expect(ExploreTabBarInset.compensation(stable: 83, live: 83) == 0)
        #expect(ExploreTabBarInset.compensation(stable: 34, live: 83) == 0)
    }

    @Test func theStableInsetHoldsWhileHiddenNeverDropsWhileShownAndFollowsARotation() {
        typealias Sample = ExploreTabBarInset.Sample
        #expect(ExploreTabBarInset.nextStable(stable: 83, live: Sample(bottom: 34, width: 402), previousWidth: 402, tabBarHidden: true) == 83)
        #expect(ExploreTabBarInset.nextStable(stable: 83, live: Sample(bottom: 34, width: 402), previousWidth: 402, tabBarHidden: false) == 83)
        #expect(ExploreTabBarInset.nextStable(stable: 0, live: Sample(bottom: 83, width: 402), previousWidth: 0, tabBarHidden: false) == 83)
        #expect(ExploreTabBarInset.nextStable(stable: 83, live: Sample(bottom: 50, width: 874), previousWidth: 402, tabBarHidden: false) == 50)
    }
}
