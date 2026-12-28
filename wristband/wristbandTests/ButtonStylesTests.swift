//
//  ButtonStylesTests.swift
//  wristbandTests
//
//  Press feedback with and without Reduce Motion, and the pill's minimum touch target.
//

import Testing
import SwiftUI
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Button styles")
struct ButtonStylesTests {

    // MARK: - AC-3: wbPressTransform truth table

    nonisolated struct TransformCase: CustomTestStringConvertible, Sendable {
        let isPressed: Bool
        let reduceMotion: Bool
        let expectedScale: CGFloat
        let expectedOpacity: Double

        var testDescription: String {
            "isPressed=\(isPressed) reduceMotion=\(reduceMotion)"
        }
    }

    nonisolated static let transformCases: [TransformCase] = [
        // idle — no transform regardless of Reduce Motion
        TransformCase(isPressed: false, reduceMotion: false, expectedScale: 1.0,                       expectedOpacity: 1.0),
        TransformCase(isPressed: false, reduceMotion: true,  expectedScale: 1.0,                       expectedOpacity: 1.0),
        // pressed, normal motion — scale down, full opacity
        TransformCase(isPressed: true,  reduceMotion: false, expectedScale: Motion.pressScale,         expectedOpacity: 1.0),
        // pressed, Reduce Motion — no scale, reduced opacity
        TransformCase(isPressed: true,  reduceMotion: true,  expectedScale: 1.0,                       expectedOpacity: Motion.pressOpacityReduced),
    ]

    @Test("wbPressTransform truth table", arguments: Self.transformCases)
    func pressTransformTruthTable(entry: TransformCase) {
        let result = wbPressTransform(isPressed: entry.isPressed, reduceMotion: entry.reduceMotion)
        #expect(result.scale == entry.expectedScale,
                "scale mismatch for \(entry.testDescription): got \(result.scale), expected \(entry.expectedScale)")
        #expect(result.opacity == entry.expectedOpacity,
                "opacity mismatch for \(entry.testDescription): got \(result.opacity), expected \(entry.expectedOpacity)")
    }

    // MARK: - AC-5: Pill dimensions

    /// Pill hit area == 44 (HIG minimum touch target).
    @Test("WBPillButtonStyle.hitAreaHeight == 44")
    func pillHitAreaHeight() {
        #expect(WBPillButtonStyle.hitAreaHeight == 44,
                "WBPillButtonStyle.hitAreaHeight: expected 44 (HIG minimum)")
    }
}
