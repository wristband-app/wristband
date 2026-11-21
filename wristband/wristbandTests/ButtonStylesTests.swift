//
//  ButtonStylesTests.swift
//  wristbandTests
//
//  Swift Testing suite for F0-05 button-styles acceptance criteria.
//  Spec: .pipeline/f0-button-styles/spec.md
//
//  AC-1: Press constants (scale 0.97, duration 0.1, pressed opacity 0.7).
//  AC-2: Disabled colours (Fill bg, Secondary fg) for every style.
//  AC-3: wbPressTransform truth table across all four (isPressed × reduceMotion) combos.
//  AC-4: Primary button height == 54 for Ink, Orange, Fill.
//  AC-5: Pill visual height == 36, hit area height == 44.
//  AC-6: Enabled bg/fg colours match V4System.dc.html values.
//  Type: buttonLabel (17/22, Bold, .headline) and pillLabel (14/18, Bold, .subheadline).
//

import Testing
import SwiftUI
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Button styles")
struct ButtonStylesTests {

    // MARK: - AC-1: Press constants

    /// Scale pressed to 0.97, matching V4System.dc.html line 17.
    @Test("Motion.pressScale == 0.97")
    func pressScale() {
        #expect(Motion.pressScale == 0.97,
                "Motion.pressScale: expected 0.97 (V4System line 17)")
    }

    /// Press animation lasts 100ms, matching V4System.dc.html line 17.
    @Test("Motion.pressDuration == 0.100")
    func pressDuration() {
        #expect(Motion.pressDuration == 0.100,
                "Motion.pressDuration: expected 0.100 (V4System line 17)")
    }

    /// Pressed opacity under Reduce Motion is 0.7, matching V4System.dc.html line 18.
    @Test("Motion.pressOpacityReduced == 0.7")
    func pressOpacityReduced() {
        #expect(Motion.pressOpacityReduced == 0.7,
                "Motion.pressOpacityReduced: expected 0.7 (V4System line 18)")
    }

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

    // MARK: - AC-4: Primary heights

    /// Ink button height == 54. V4System.dc.html line 144 (`height: 54px`).
    @Test("WBInkButtonStyle.height == 54")
    func inkHeight() {
        #expect(WBInkButtonStyle.height == 54,
                "WBInkButtonStyle.height: expected 54 (V4System line 144)")
    }

    /// Orange button height == 54. V4System.dc.html line 143 (`height: 54px`).
    @Test("WBOrangeButtonStyle.height == 54")
    func orangeHeight() {
        #expect(WBOrangeButtonStyle.height == 54,
                "WBOrangeButtonStyle.height: expected 54 (V4System line 143)")
    }

    /// Fill button height == 54. V4System.dc.html line 145 (`height: 54px`).
    @Test("WBFillButtonStyle.height == 54")
    func fillHeight() {
        #expect(WBFillButtonStyle.height == 54,
                "WBFillButtonStyle.height: expected 54 (V4System line 145)")
    }

    // MARK: - AC-5: Pill dimensions

    /// Pill visual height == 36. V4System.dc.html line 146 (`height: 36px`).
    @Test("WBPillButtonStyle.visualHeight == 36")
    func pillVisualHeight() {
        #expect(WBPillButtonStyle.visualHeight == 36,
                "WBPillButtonStyle.visualHeight: expected 36 (V4System line 146)")
    }

    /// Pill hit area == 44 (HIG minimum touch target).
    @Test("WBPillButtonStyle.hitAreaHeight == 44")
    func pillHitAreaHeight() {
        #expect(WBPillButtonStyle.hitAreaHeight == 44,
                "WBPillButtonStyle.hitAreaHeight: expected 44 (HIG minimum)")
    }

    // MARK: - AC-6: Enabled colours

    /// Ink: wbInk bg, wbPaper fg. V4System line 144.
    @Test("WBInkButtonStyle enabled bg == wbInk, fg == wbPaper")
    func inkEnabledColors() {
        #expect(WBInkButtonStyle.enabledBackground == Color.wbInk)
        #expect(WBInkButtonStyle.enabledForeground == Color.wbPaper)
    }

    @Test("WBDangerButtonStyle colours and height (F10-05a)")
    func dangerStyle() {
        #expect(WBDangerButtonStyle.enabledBackground == Color.wbDanger)
        #expect(WBDangerButtonStyle.enabledForeground == Color.wbPaper)
        #expect(WBDangerButtonStyle.disabledBackground == Color.wbFill)
        #expect(WBDangerButtonStyle.disabledForeground == Color.wbSecondary)
        #expect(WBDangerButtonStyle.height == 54)
    }

    /// Orange: wbOrange bg, wbPaper fg (accepted 4.15:1 exception). V4System line 143.
    @Test("WBOrangeButtonStyle enabled bg == wbOrange, fg == wbPaper")
    func orangeEnabledColors() {
        #expect(WBOrangeButtonStyle.enabledBackground == Color.wbOrange)
        #expect(WBOrangeButtonStyle.enabledForeground == Color.wbPaper)
    }

    /// Fill: wbFill bg, wbInk fg. V4System line 145.
    @Test("WBFillButtonStyle enabled bg == wbFill, fg == wbInk")
    func fillEnabledColors() {
        #expect(WBFillButtonStyle.enabledBackground == Color.wbFill)
        #expect(WBFillButtonStyle.enabledForeground == Color.wbInk)
    }

    /// Text ink: clear bg, wbInk fg.
    @Test("WBTextButtonStyle ink enabled bg == clear, fg == wbInk")
    func textInkEnabledColors() {
        #expect(WBTextButtonStyle(variant: .ink).enabledForeground == Color.wbInk)
        #expect(WBTextButtonStyle.enabledBackground == Color.clear)
    }

    /// Text orange: clear bg, wbOrangeText fg. V4System line 15 (`a{color:#C43507}`).
    @Test("WBTextButtonStyle orange enabled bg == clear, fg == wbOrangeText")
    func textOrangeEnabledColors() {
        #expect(WBTextButtonStyle(variant: .orange).enabledForeground == Color.wbOrangeText)
        #expect(WBTextButtonStyle.enabledBackground == Color.clear)
    }

    /// Pill: wbFill bg, wbInk fg. V4System line 146.
    @Test("WBPillButtonStyle enabled bg == wbFill, fg == wbInk")
    func pillEnabledColors() {
        #expect(WBPillButtonStyle.enabledBackground == Color.wbFill)
        #expect(WBPillButtonStyle.enabledForeground == Color.wbInk)
    }

    // MARK: - AC-2: Disabled colours — Fill bg + Secondary fg for every style

    @Test("WBInkButtonStyle disabled bg == wbFill, fg == wbSecondary")
    func inkDisabledColors() {
        #expect(WBInkButtonStyle.disabledBackground == Color.wbFill)
        #expect(WBInkButtonStyle.disabledForeground == Color.wbSecondary)
    }

    @Test("WBOrangeButtonStyle disabled bg == wbFill, fg == wbSecondary")
    func orangeDisabledColors() {
        #expect(WBOrangeButtonStyle.disabledBackground == Color.wbFill)
        #expect(WBOrangeButtonStyle.disabledForeground == Color.wbSecondary)
    }

    @Test("WBFillButtonStyle disabled bg == wbFill, fg == wbSecondary")
    func fillDisabledColors() {
        #expect(WBFillButtonStyle.disabledBackground == Color.wbFill)
        #expect(WBFillButtonStyle.disabledForeground == Color.wbSecondary)
    }

    @Test("WBTextButtonStyle disabled bg == wbFill, fg == wbSecondary")
    func textDisabledColors() {
        #expect(WBTextButtonStyle.disabledBackground == Color.wbFill)
        #expect(WBTextButtonStyle.disabledForeground == Color.wbSecondary)
    }

    @Test("WBPillButtonStyle disabled bg == wbFill, fg == wbSecondary")
    func pillDisabledColors() {
        #expect(WBPillButtonStyle.disabledBackground == Color.wbFill)
        #expect(WBPillButtonStyle.disabledForeground == Color.wbSecondary)
    }

    // MARK: - Pill horizontal padding

    /// Pill horizontal padding == Spacing.md (16). V4System line 146 (`padding: 0 16px`).
    @Test("WBPillButtonStyle.horizontalPadding == Spacing.md (16)")
    func pillHorizontalPadding() {
        #expect(WBPillButtonStyle.horizontalPadding == Spacing.md,
                "WBPillButtonStyle.horizontalPadding: expected Spacing.md (\(Spacing.md)) (V4System line 146)")
    }

    // MARK: - Type tokens: buttonLabel

    /// buttonLabel: 17pt, 22pt line height, tracking 0, relativeTo .headline, Bold.
    /// Source: V4System.dc.html lines 143–145 (`font-size: 17px; font-weight: 700`).
    @Test("WBType.buttonLabel values match V4System lines 143–145")
    func buttonLabelToken() {
        #expect(WBType.buttonLabel.size == 17,
                "buttonLabel size: expected 17 (V4System lines 143–145)")
        #expect(WBType.buttonLabel.lineHeight == 22,
                "buttonLabel lineHeight: expected 22")
        #expect(WBType.buttonLabel.tracking == 0,
                "buttonLabel tracking: expected 0 (V4System lines 143–145)")
        #expect(WBType.buttonLabel.relativeTo == Font.TextStyle.headline,
                "buttonLabel relativeTo: expected .headline")
        #expect(WBType.buttonLabel.weightName == "Bold",
                "buttonLabel weightName: expected Bold (font-weight: 700)")
        #expect(WBType.buttonLabel.postScriptName == "PlusJakartaSans-Bold",
                "buttonLabel postScriptName: expected PlusJakartaSans-Bold")
    }

    // MARK: - Type tokens: pillLabel

    /// pillLabel: 14pt, 18pt line height, tracking 0, relativeTo .subheadline, Bold.
    /// Source: V4System.dc.html line 146 (`font-size: 14px; font-weight: 700`).
    @Test("WBType.pillLabel values match V4System line 146")
    func pillLabelToken() {
        #expect(WBType.pillLabel.size == 14,
                "pillLabel size: expected 14 (V4System line 146)")
        #expect(WBType.pillLabel.lineHeight == 18,
                "pillLabel lineHeight: expected 18")
        #expect(WBType.pillLabel.tracking == 0,
                "pillLabel tracking: expected 0 (V4System line 146)")
        #expect(WBType.pillLabel.relativeTo == Font.TextStyle.subheadline,
                "pillLabel relativeTo: expected .subheadline")
        #expect(WBType.pillLabel.weightName == "Bold",
                "pillLabel weightName: expected Bold (font-weight: 700)")
        #expect(WBType.pillLabel.postScriptName == "PlusJakartaSans-Bold",
                "pillLabel postScriptName: expected PlusJakartaSans-Bold")
    }
}
