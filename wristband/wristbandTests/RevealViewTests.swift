//
//  RevealViewTests.swift
//  wristbandTests
//
//  Swift Testing suite for RevealView-related logic (F4-03).
//  Pure state / resolver tests — no SwiftUI host required.
//
//  Tests confirm the Motion.resolved path that RevealView uses to choose between
//  the arrival spring and the reduced cross-fade. The resolver is exercised here
//  to give a focused, intent-pinning test for the Reveal animation path without
//  requiring a full view host.
//

import Testing
import SwiftUI
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("RevealView — animation resolver")
struct RevealViewTests {

    @Test("Motion.resolved with reduceMotion false returns Motion.arrival unchanged")
    func resolvedNormalModeReturnsArrival() {
        #expect(
            Motion.resolved(Motion.arrival, reduceMotion: false) == Motion.arrival,
            "RevealView normal mode: Motion.resolved(arrival, false) must equal Motion.arrival"
        )
    }

    @Test("Motion.resolved with reduceMotion true returns Motion.reduced")
    func resolvedReduceMotionReturnsReduced() {
        #expect(
            Motion.resolved(Motion.arrival, reduceMotion: true) == Motion.reduced,
            "RevealView reduce-motion mode: Motion.resolved(arrival, true) must equal Motion.reduced"
        )
    }

    @Test("RevealView renders for .posted outcome without crashing")
    func rendersPostedWithoutCrashing() throws {
        let wristband = Wristband(
            eventName: "Night Fever",
            venueName: "Rogers Place",
            date: Date(),
            score: 9,
            serial: nil
        )
        let renderer = ImageRenderer(
            content: RevealView(wristband: wristband, outcome: .posted) {}
        )
        renderer.proposedSize = ProposedViewSize(width: 390, height: 844)
        let image = try #require(renderer.uiImage, "RevealView (.posted) must render without crashing")
        #expect(image.size.width > 0)
    }

    @Test("RevealView renders for .queued outcome without crashing")
    func rendersQueuedWithoutCrashing() throws {
        let wristband = Wristband(
            eventName: "Night Fever",
            venueName: "Rogers Place",
            date: Date(),
            score: 7,
            serial: nil
        )
        let renderer = ImageRenderer(
            content: RevealView(wristband: wristband, outcome: .queued) {}
        )
        renderer.proposedSize = ProposedViewSize(width: 390, height: 844)
        let image = try #require(renderer.uiImage, "RevealView (.queued) must render without crashing")
        #expect(image.size.width > 0)
    }

    @Test("RevealView renders under Reduce Motion without crashing")
    func rendersReduceMotionWithoutCrashing() throws {
        let wristband = Wristband(
            eventName: "Night Fever",
            venueName: "Rogers Place",
            date: Date(),
            score: 9,
            serial: nil
        )
        let renderer = ImageRenderer(
            content: RevealView(wristband: wristband, outcome: .posted) {}
                .environment(\.wbReduceMotion, true)
        )
        renderer.proposedSize = ProposedViewSize(width: 390, height: 844)
        let image = try #require(renderer.uiImage, "RevealView (Reduce Motion) must render without crashing")
        #expect(image.size.width > 0)
    }
}
