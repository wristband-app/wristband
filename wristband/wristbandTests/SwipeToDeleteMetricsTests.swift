//
//  SwipeToDeleteMetricsTests.swift
//  wristbandTests
//
//  F4-04: the release decision of the swipe-to-delete row.
//

import Testing
import CoreGraphics
@testable import wristband

@Suite("SwipeToDeleteMetrics")
struct SwipeToDeleteMetricsTests {

    private let rowWidth: CGFloat = 350
    private let revealWidth: CGFloat = 88

    private func outcome(_ offset: CGFloat, velocity: CGFloat = 0) -> SwipeOutcome {
        SwipeToDeleteMetrics.outcome(offset: offset, velocity: velocity, rowWidth: rowWidth, revealWidth: revealWidth)
    }

    @Test("a slow small drag closes")
    func slowSmallDragCloses() { #expect(outcome(-30) == .close) }

    @Test("a slow drag past half the reveal width opens")
    func slowDragPastHalfRevealOpens() { #expect(outcome(-60) == .open) }

    @Test("a slow drag past 60% of the row deletes")
    func slowDragPastSixtyPercentDeletes() { #expect(outcome(-220) == .delete) }

    @Test("a fast left flick from a small offset deletes by projection")
    func fastLeftFlickDeletes() { #expect(outcome(-20, velocity: -1500) == .delete) }

    @Test("a right flick on an open row closes")
    func rightFlickClosesOpenRow() { #expect(outcome(-88, velocity: 800) == .close) }

    @Test("projected offset at zero velocity is the offset")
    func projectionAtRestIsOffset() {
        #expect(SwipeToDeleteMetrics.projectedOffset(offset: -42, velocity: 0) == -42)
    }
}
