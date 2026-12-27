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

    @Test("the line says which band it is and where it ranks")
    func revealLine() throws {
        let stack = ProfileFixtures.wristbands()
        let second = WristbandRanking.ranked(stack)[1]
        var new = second.wristband
        new = Wristband(eventName: new.eventName, venueName: new.venueName, date: new.date,
                        score: new.score, serial: nil, eventID: second.event.id)
        #expect(RevealCopy.line(for: new, in: stack)
                == "Night Fever is band number 11.\nIt's your second-best night so far.")
        #expect(RevealCopy.line(for: second.wristband, in: stack).hasPrefix("Night Fever is updated."))
        #expect(RevealCopy.line(for: new, in: [second]) == "Night Fever is where it starts.")
        #expect(RevealCopy.line(for: new, in: []) == "Night Fever is yours.")
    }
}
