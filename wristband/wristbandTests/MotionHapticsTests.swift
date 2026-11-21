//
//  MotionHapticsTests.swift
//  wristbandTests
//
//  Swift Testing suite for F0-03 motion-haptics acceptance criteria.
//  Spec: .pipeline/f0-motion-haptics/spec.md
//
//  AC-2: Motion numeric constants match V4Motion.dc.html.
//  AC-3: Animation statics equal their explicit spring / ease forms.
//  AC-4: Motion.resolved(_:reduceMotion:) returns reduced / identity correctly.
//  AC-5: Haptics functions return the expected SensoryFeedback values.
//

import Testing
import SwiftUI
@testable import wristband

// MARK: - Suite: Motion tokens

@MainActor
@Suite("Motion tokens")
struct MotionTokensTests {

    // MARK: - AC-2: numeric constants

    nonisolated static let numericCases: [(name: String, got: Double, expected: Double)] = [
        ("standardResponse", Motion.standardResponse, 0.35),
        ("standardDamping",  Motion.standardDamping,  1.0),
        ("flickResponse",    Motion.flickResponse,    0.30),
        ("flickDamping",     Motion.flickDamping,     0.8),
        ("arrivalResponse",  Motion.arrivalResponse,  0.40),
        ("arrivalDamping",   Motion.arrivalDamping,   0.8),
        ("reducedDuration",  Motion.reducedDuration,  0.2),
        ("pressDuration",    Motion.pressDuration,    0.1),
    ]

    @Test("numeric constants match V4Motion.dc.html",
          arguments: Self.numericCases)
    func numericConstant(entry: (name: String, got: Double, expected: Double)) {
        #expect(entry.got == entry.expected,
                "Motion.\(entry.name) = \(entry.got), expected \(entry.expected)")
    }

    @Test("pressScale matches spec")
    func pressScale() {
        #expect(Motion.pressScale == 0.97)
    }

    @Test("pressOpacityReduced matches spec")
    func pressOpacityReduced() {
        #expect(Motion.pressOpacityReduced == 0.7)
    }

    // MARK: - AC-3: Animation statics

    @Test("Animation statics equal their explicit spring / ease forms")
    func animationStatics() {
        #expect(Motion.standard == Animation.spring(response: 0.35, dampingFraction: 1.0))
        #expect(Motion.flick    == Animation.spring(response: 0.30, dampingFraction: 0.8))
        #expect(Motion.arrival  == Animation.spring(response: 0.40, dampingFraction: 0.8))
        #expect(Motion.reduced  == Animation.easeInOut(duration: 0.2))
    }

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

    // MARK: - wbReduceMotion environment key (spec deviation)
    //
    // \.accessibilityReduceMotion is read-only in iOS 26.4, so the developer added
    // @Entry var wbReduceMotion: Bool = false as a writable override.
    // MotionAnimationModifier computes:  reduceMotion = systemReduceMotion || wbReduceMotionOverride
    // These tests pin the default and validate that the OR paths feed Motion.resolved correctly.

    @Test("wbReduceMotion environment key defaults to false")
    func wbReduceMotionDefaultIsFalse() {
        #expect(EnvironmentValues().wbReduceMotion == false,
                "wbReduceMotion must default to false so it never accidentally enables Reduce Motion")
    }

    @Test("wbReduceMotion override true maps to Motion.reduced via resolved",
          arguments: Self.springCases)
    func resolvedWhenWbReduceMotionOverrideIsTrue(entry: (name: String, animation: Animation)) {
        // Simulates the MotionAnimationModifier OR path:
        //   reduceMotion = systemReduceMotion(false) || wbReduceMotionOverride(true)  →  true
        let systemReduceMotion = false
        let wbReduceMotionOverride = true
        let effective = systemReduceMotion || wbReduceMotionOverride
        #expect(
            Motion.resolved(entry.animation, reduceMotion: effective) == Motion.reduced,
            "When wbReduceMotion is true, Motion.resolved should return Motion.reduced for \(entry.name)"
        )
    }

    @Test("wbReduceMotion override false with no system flag leaves animation unchanged",
          arguments: Self.springCases)
    func resolvedWhenBothFlagsAreFalse(entry: (name: String, animation: Animation)) {
        // Simulates the MotionAnimationModifier OR path:
        //   reduceMotion = systemReduceMotion(false) || wbReduceMotionOverride(false)  →  false
        let systemReduceMotion = false
        let wbReduceMotionOverride = false
        let effective = systemReduceMotion || wbReduceMotionOverride
        #expect(
            Motion.resolved(entry.animation, reduceMotion: effective) == entry.animation,
            "When both reduce-motion flags are false, Motion.resolved should return \(entry.name) unchanged"
        )
    }
}

// MARK: - Suite: Haptics tokens

@MainActor
@Suite("Haptics tokens")
struct HapticsTokensTests {

    // MARK: - AC-5: SensoryFeedback values

    @Test("land returns .success")
    func landHaptic() {
        #expect(Haptics.land() == SensoryFeedback.success)
    }

    @Test("selection returns .selection")
    func selectionHaptic() {
        #expect(Haptics.selection() == SensoryFeedback.selection)
    }

    @Test("sheetOpen returns .impact(weight: .light)")
    func sheetOpenHaptic() {
        #expect(Haptics.sheetOpen() == SensoryFeedback.impact(weight: .light))
    }

    @Test("delete returns .warning")
    func deleteHaptic() {
        #expect(Haptics.delete() == SensoryFeedback.warning)
    }
}
