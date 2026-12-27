//
//  DesignTokensTests.swift
//  wristbandTests
//
//  Swift Testing suite for F0-01 design-tokens acceptance criteria.
//  Spec: .pipeline/f0-design-tokens/spec.md
//
//  AC-2: Every named colour resolves from the asset catalog (non-nil UIColor).
//  AC-3: Each colour's sRGB components match the spec hex in the light trait
//        (tolerance ≤ 1/255 for float round-trip).
//  AC-3b: wbPaper / wbFill / wbHairline / wbNight match their dark-override hex.
//  AC-4: Spacing and Radius static values are exact.
//

import Testing
import UIKit
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Design tokens")
struct DesignTokensTests {

    // MARK: - Token data

    /// (asset-catalog name, light sRGB hex)
    nonisolated static let colourLightHex: [(name: String, hex: UInt32)] = [
        ("wbOrange",     0xE4410A),
        ("wbInk",        0x141418),
        ("wbPaper",      0xFFFFFF),
        ("wbFill",       0xF4F4F7),
        ("wbHairline",   0xE9E9EE),
        ("wbSecondary",  0x6E6E7A),
        ("wbOrangeText", 0xC43507),
        ("wbDanger",     0xB02C08),
        ("wbNight",      0x0E0E11),
        ("wbBandOrange",   0xE4410A), // user chose the V4System colour at the F0 checkpoint
        ("wbInkMuted",     0x4A4A55), // F1-02: subtitle/marketing body copy; V4Welcome line 39
        ("wbInputError",   0xC4320A), // F1-04: 1.5pt inset outline on error-state field; V4Username line 51
        ("wbAvailable",    0x0B6B50), // F1-04: "Available" success text under the field; V4Username line 43
        ("wbGrabber",      0xD9D9E0), // F4-01: sheet grabber pill fill (V4Log line 26)
        ("wbDashedStroke", 0xB8B8C2), // F4-01: photos placeholder dashed border (V4Log line 55)
        ("wbTicketmaster", 0x026CDF), // F5-01
        ("wbAvatar1", 0xFFE3D6), // F5-01
        ("wbAvatar2", 0xE3E8FF), // F5-01
        ("wbAvatar3", 0xDDF5EC), // F5-01
        ("wbAvatar4", 0xF3E3FF), // F5-01
        ("wbAvatarInk1", 0x9E2A05), // F5-01
        ("wbAvatarInk2", 0x2B3FBF), // F5-01
        ("wbAvatarInk3", 0x0B6B50), // F5-01
        ("wbAvatarInk4", 0x6B2BB0), // F5-01
        ("wbStackPlate1", 0xEE7B52), // F5-01
        ("wbStackPlate2", 0xF6B49B), // F5-01
        ("wbToastAction", 0xFF8A5C), // F4-04: toast action label on ink; V4States line 134
        ("wbPosterGlow", 0x40404C), // F7-02: poster gradient centre; V4Home line 36
        ("wbPosterMid",  0x1D1D23), // F7-02: poster gradient 55% stop; V4Home line 36
        ("wbNightTile",   0x26262C), // F8-01: Share tile and action circles; V4Share
        ("wbNightChecker", 0x303038), // F8-01: transparency checkerboard; V4Share
        ("wbOrangeOnNight", 0xFF6A3C), // F8-01: score digit and ring on Night exports; V4Share
        ("wbNightSecondary", 0xB8B8C2), // F8-01: caption on Night; V4Share
        ("wbShowPink",   0xFF8FBF), // v8: per-show band colours
        ("wbShowBlue",   0x3D8BFF),
        ("wbShowViolet", 0x9478FF),
        ("wbShowMint",   0x19B88F),
        ("wbShowYellow", 0xF2C230),
        ("wbShowCoral",  0xFF5A3C),
        ("wbGhostBand",  0xE1E1E8), // v8: a ring the viewer doesn't share
    ]

    /// (asset-catalog name, dark-override sRGB hex)
    nonisolated static let colourDarkHex: [(name: String, hex: UInt32)] = [
        ("wbPaper",    0x0E0E11),
        ("wbFill",     0x1C1C22),
        ("wbHairline", 0x2A2A30),
        ("wbNight",    0x0E0E11), // explicitly identical to light by design
    ]

    // MARK: - Helpers

    /// Extracts linear sRGB components (r, g, b) from a UIColor.
    private func rgb(_ color: UIColor) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b)
    }

    /// Converts a 0xRRGGBB UInt32 to fractional sRGB components.
    private func expected(_ hex: UInt32) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        (
            r: CGFloat((hex >> 16) & 0xFF) / 255.0,
            g: CGFloat((hex >>  8) & 0xFF) / 255.0,
            b: CGFloat( hex        & 0xFF) / 255.0
        )
    }

    // MARK: - AC-2: existence

    @Test("each colour set exists in the asset catalog",
          arguments: Self.colourLightHex)
    func colourExists(entry: (name: String, hex: UInt32)) {
        #expect(UIColor(named: entry.name, in: .main, compatibleWith: nil) != nil,
                "UIColor(named: \"\(entry.name)\") returned nil — colorset missing from asset catalog")
    }

    // MARK: - AC-3: light hex

    @Test("each colour matches its spec hex in light trait",
          arguments: Self.colourLightHex)
    func colourLightHexMatch(entry: (name: String, hex: UInt32)) throws {
        let base = try #require(UIColor(named: entry.name, in: .main, compatibleWith: nil),
                                "UIColor(named: \"\(entry.name)\") must not be nil")
        let resolved = base.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let got = rgb(resolved)
        let exp = expected(entry.hex)
        let tol: CGFloat = 1.0 / 255.0
        #expect(abs(got.r - exp.r) <= tol,
                "\(entry.name) red: got \(got.r), expected \(exp.r) (hex 0x\(String(entry.hex, radix: 16, uppercase: true)))")
        #expect(abs(got.g - exp.g) <= tol,
                "\(entry.name) green: got \(got.g), expected \(exp.g)")
        #expect(abs(got.b - exp.b) <= tol,
                "\(entry.name) blue: got \(got.b), expected \(exp.b)")
    }

    // MARK: - AC-3b: dark overrides

    @Test("dark overrides match spec hex",
          arguments: Self.colourDarkHex)
    func colourDarkOverride(entry: (name: String, hex: UInt32)) throws {
        let base = try #require(UIColor(named: entry.name, in: .main, compatibleWith: nil),
                                "UIColor(named: \"\(entry.name)\") must not be nil")
        let resolved = base.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        let got = rgb(resolved)
        let exp = expected(entry.hex)
        let tol: CGFloat = 1.0 / 255.0
        #expect(abs(got.r - exp.r) <= tol,
                "\(entry.name) dark red: got \(got.r), expected \(exp.r)")
        #expect(abs(got.g - exp.g) <= tol,
                "\(entry.name) dark green: got \(got.g), expected \(exp.g)")
        #expect(abs(got.b - exp.b) <= tol,
                "\(entry.name) dark blue: got \(got.b), expected \(exp.b)")
    }

    // MARK: - AC-4: spacing

    @Test("spacing values match spec")
    func spacingValues() {
        #expect(Spacing.xxs == 4)
        #expect(Spacing.xs  == 8)
        #expect(Spacing.sm  == 12)
        #expect(Spacing.md  == 16)
        #expect(Spacing.lg  == 20)
        #expect(Spacing.xl  == 24)
        #expect(Spacing.xxl == 32)
        #expect(Spacing.section == 28) // F2-02 V4SearchStart section gap
    }

    // MARK: - AC-4: radius

    @Test("radius values match spec")
    func radiusValues() {
        #expect(Radius.row    == 10)
        #expect(Radius.field  == 12)
        #expect(Radius.hero   == 14)
        #expect(Radius.poster == 16)
        #expect(Radius.sheet  == 28)
    }
}
