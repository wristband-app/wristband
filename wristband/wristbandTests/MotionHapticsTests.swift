//
//  MotionHapticsTests.swift
//  wristbandTests
//
//  Reduce Motion swaps every spring for the reduced animation.
//

import Testing
import SwiftUI
@testable import wristband

// MARK: - Suite: Motion tokens

@MainActor
@Suite("Motion tokens")
struct MotionTokensTests {

    // MARK: - AC-4: Reduce Motion resolver

    nonisolated static let springCases: [(name: String, animation: Animation)] = [
        ("standard", Motion.standard),
        ("flick",    Motion.flick),
        ("arrival",  Motion.arrival),
    ]

    @Test("resolved returns Motion.reduced when reduceMotion is true",
          arguments: Self.springCases)
    func resolvedReduceMotionOn(entry: (name: String, animation: Animation)) {
        #expect(
            Motion.resolved(entry.animation, reduceMotion: true) == Motion.reduced,
            "Motion.resolved(\(entry.name), reduceMotion: true) should equal Motion.reduced"
        )
    }

    @Test("resolved returns input unchanged when reduceMotion is false",
          arguments: Self.springCases)
    func resolvedReduceMotionOff(entry: (name: String, animation: Animation)) {
        #expect(
            Motion.resolved(entry.animation, reduceMotion: false) == entry.animation,
            "Motion.resolved(\(entry.name), reduceMotion: false) should return unchanged animation"
        )
    }
}
