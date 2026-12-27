//
//  WBButtonStyles.swift
//  wristband
//
//  Five ButtonStyle conformances for the Wristband design system.
//  Values: V4System.dc.html Controls panel, lines 141–151.
//  Press feedback: V4System.dc.html lines 17–18 (scale 0.97 / 100ms; opacity 0.7 RM).
//
//  Style map:
//    .wbOrange     — Orange bg (#E4410A), white label. Reserved for the single
//                    collect-wristband action per flow. Never auto-applied. See
//                    wristband-ui principles 1–2.
//    .wbInk        — Ink bg (#141418), white label. Default primary.
//    .wbFill       — Fill bg (#F4F4F7), Ink label. Secondary primary.
//    .wbTextInk    — No bg, Ink label. Text CTA.
//    .wbTextOrange — No bg, OrangeText label (#C43507). Links and secondary CTAs.
//    .wbDanger     — Danger bg, Paper label, 54pt capsule. Destructive confirm only (Delete account).
//    .wbPill       — Fill bg, Ink label, 36pt capsule. Row actions: Log, Follow.
//
//  Disabled rule: Fill background + Secondary text. Never opacity.
//  Press rule: scale 0.97 (normal) or opacity 0.7 (Reduce Motion). Never via .wbAnimation.
//

import SwiftUI

// MARK: - Press transform helper

/// Computes the scale and opacity for a button press.
///
/// Returns `(scale: 1.0, opacity: 1.0)` when `isPressed` is `false`.
/// When pressed: scale `Motion.pressScale` in normal mode;
/// opacity `Motion.pressOpacityReduced` under Reduce Motion (scale stays 1.0).
/// Source: V4System.dc.html lines 17–18.
func wbPressTransform(
    isPressed: Bool,
    reduceMotion: Bool
) -> (scale: CGFloat, opacity: Double) {
    guard isPressed else { return (scale: 1.0, opacity: 1.0) }
    if reduceMotion {
        return (scale: 1.0, opacity: Motion.pressOpacityReduced)
    } else {
        return (scale: Motion.pressScale, opacity: 1.0)
    }
}

// MARK: - WBPressModifier

private struct WBPressModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    let isPressed: Bool

    func body(content: Content) -> some View {
        let transform = wbPressTransform(isPressed: isPressed, reduceMotion: reduceMotion)
        content
            .scaleEffect(transform.scale)
            .opacity(transform.opacity)
            // Applied directly — not via .wbAnimation — so the press easeOut fires
            // at exactly 100ms in both normal and Reduce Motion modes. The Reduce
            // Motion fallback is handled by switching the transform (scale → opacity),
            // not the animation duration.
            .animation(.easeOut(duration: Motion.pressDuration), value: isPressed)
    }
}

// MARK: - WBInkButtonStyle

/// Ink-filled capsule button. Default primary action.
///
/// Background: `wbInk` (#141418) · Label: `wbPaper` (#FFFFFF) · Height: 54pt.
/// Source: V4System.dc.html line 144.
struct WBInkButtonStyle: ButtonStyle {
    static let enabledBackground: Color = .wbInk
    static let enabledForeground: Color = .wbPaper
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary
    /// Minimum height in points. V4System.dc.html line 144 (`height: 54px`).
    static let height: CGFloat = 54

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = isEnabled ? Self.enabledBackground : Self.disabledBackground
        let fg: Color = isEnabled ? Self.enabledForeground : Self.disabledForeground

        configuration.label
            .wbType(.buttonLabel)
            .foregroundStyle(fg)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(Capsule().fill(bg))
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - WBOrangeButtonStyle

/// Orange-filled capsule button.
///
/// Reserved for the **one** collect-wristband action per flow. Never auto-applied; callers
/// must explicitly choose `.buttonStyle(.wbOrange)`.
///
/// Background: `wbOrange` (#E4410A) · Label: `wbPaper` (white).
/// Note: white-on-orange is 4.15:1 — below WCAG AA for normal text, but an accepted
/// v4 design exception. See wristband-ui accessibility.md line 23.
/// Height: 54pt · Source: V4System.dc.html line 143.
struct WBOrangeButtonStyle: ButtonStyle {
    static let enabledBackground: Color = .wbOrange
    /// White label: accepted 4.15:1 contrast exception — accessibility.md line 23.
    static let enabledForeground: Color = .wbPaper
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary
    /// Minimum height in points. V4System.dc.html line 143 (`height: 54px`).
    static let height: CGFloat = 54

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = isEnabled ? Self.enabledBackground : Self.disabledBackground
        let fg: Color = isEnabled ? Self.enabledForeground : Self.disabledForeground

        configuration.label
            .wbType(.buttonLabel)
            .foregroundStyle(fg)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(Capsule().fill(bg))
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - WBDangerButtonStyle

/// Danger-filled capsule button. Destructive confirmation only (B20 Delete account).
///
/// Background: `wbDanger` · Label: `wbPaper` · Height: 54pt.
/// Source: V4Delete (`#C4320A`, mapped to `wbDanger` per the 2026-11-16 decision).
struct WBDangerButtonStyle: ButtonStyle {
    static let enabledBackground: Color = .wbDanger
    static let enabledForeground: Color = .wbPaper
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary
    static let height: CGFloat = 54

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = isEnabled ? Self.enabledBackground : Self.disabledBackground
        let fg: Color = isEnabled ? Self.enabledForeground : Self.disabledForeground

        configuration.label
            .wbType(.buttonLabel)
            .foregroundStyle(fg)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(Capsule().fill(bg))
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - WBFillButtonStyle

/// Fill-background capsule button. Secondary primary.
///
/// Background: `wbFill` (#F4F4F7) · Label: `wbInk` (#141418) · Height: 54pt.
/// Source: V4System.dc.html line 145.
struct WBFillButtonStyle: ButtonStyle {
    static let enabledBackground: Color = .wbFill
    static let enabledForeground: Color = .wbInk
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary
    /// Minimum height in points. V4System.dc.html line 145 (`height: 54px`).
    static let height: CGFloat = 54

    /// White on a page flooded with a show's colour.
    var background: Color = enabledBackground

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = isEnabled ? background : Self.disabledBackground
        let fg: Color = isEnabled ? Self.enabledForeground : Self.disabledForeground

        configuration.label
            .wbType(.buttonLabel)
            .foregroundStyle(fg)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(Capsule().fill(bg))
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - WBTextButtonStyle

/// Text-only button (no background in enabled state).
///
/// Two colour variants: `.ink` for default CTAs, `.orange` for links and secondary actions.
/// Disabled state: Fill background + Secondary label — consistent with all other styles.
/// Source: V4System.dc.html line 15 (OrangeText `#C43507`).
struct WBTextButtonStyle: ButtonStyle {

    // MARK: Variant

    enum Variant {
        case ink, orange, paper
    }

    // MARK: Colour constants

    static let enabledBackground: Color = .clear
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary

    var enabledForeground: Color {
        switch variant {
        case .ink:    return .wbInk
        case .orange: return .wbOrangeText
        case .paper:  return .wbPaper // on Night surfaces (Reveal)
        }
    }

    // MARK: Properties

    let variant: Variant

    @Environment(\.isEnabled) private var isEnabled

    // MARK: ButtonStyle

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = isEnabled ? Self.enabledBackground : Self.disabledBackground
        let fg: Color = isEnabled ? enabledForeground : Self.disabledForeground

        configuration.label
            .wbType(.buttonLabel)
            .foregroundStyle(fg)
            .background(Capsule().fill(bg))
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - ShrinkAtAccessibilitySizes

/// One line that shrinks at AX sizes; leaves the label (and any parent lineLimit) untouched otherwise.
private struct ShrinkAtAccessibilitySizes: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let factor: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            content.lineLimit(1).minimumScaleFactor(factor)
        } else {
            content
        }
    }
}

// MARK: - WBPillButtonStyle

/// Compact capsule button. Row actions: Log, Follow, Request this show, etc.
///
/// Three tints via `Tint` enum. Default `.fill`: Fill background, Ink label.
/// Visual height: 36pt. Hit area padded to 44pt minimum. Horizontal padding: `Spacing.md`.
///
/// Note: `.ink` tint (Ink bg, Paper label) is distinct from `WBInkButtonStyle` (54pt primary).
/// This pill is 36/44pt for inline row and empty-state actions. See V4Search "Follow" and
/// "Request this show".
///
/// Source: V4System.dc.html line 146.
struct WBPillButtonStyle: ButtonStyle {

    // MARK: - Tint

    /// Colour variant for the pill.
    /// - `fill`: Fill background, Ink label (default). General row actions.
    /// - `orange`: Orange background, Paper label. Accepted 4.15:1 contrast exception. E.g. B02/B03 "Log".
    /// - `ink`: Ink background, Paper label. V4Search "Follow" (people row) and
    ///          "Request this show" (empty-state CTA). Distinct from WBInkButtonStyle (54pt primary).
    /// - `paper`: Paper background, Ink label. On a Fill surface, e.g. the notifications banner's Dismiss.
    enum Tint { case fill, orange, ink, paper }

    // MARK: - Constants

    static let enabledBackground: Color = .wbFill
    static let enabledForeground: Color = .wbInk
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary
    /// Visual height of the pill capsule. V4System.dc.html line 146 (`height: 36px`).
    static let visualHeight: CGFloat = 36
    /// Total touch target height including vertical padding (HIG minimum 44pt).
    static let hitAreaHeight: CGFloat = 44
    /// Horizontal content padding. V4System.dc.html line 146 (`padding: 0 16px`).
    static let horizontalPadding: CGFloat = Spacing.md

    // MARK: - Properties

    var tint: Tint

    init(_ tint: Tint = .fill) { self.tint = tint }

    @Environment(\.isEnabled) private var isEnabled
    /// At AX sizes the label shrinks to fit on one line instead of breaking mid-word.
    private static let accessibilityMinimumScaleFactor: CGFloat = 0.5

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color
        let fg: Color
        if !isEnabled {
            bg = Self.disabledBackground
            fg = Self.disabledForeground
        } else {
            switch tint {
            case .fill:   bg = Self.enabledBackground; fg = Self.enabledForeground
            case .orange: bg = .wbOrange;              fg = .wbPaper
            case .ink:    bg = .wbInk;                 fg = .wbPaper
            case .paper:  bg = .wbPaper;               fg = .wbInk
            }
        }
        let verticalPadding = (Self.hitAreaHeight - Self.visualHeight) / 2  // 4pt each side

        // Explicit return prevents Swift from treating the if/else block above as an
        // implicit-return expression (Swift 5.9 "if expressions").
        return configuration.label
            .wbType(.pillLabel)
            .modifier(ShrinkAtAccessibilitySizes(factor: Self.accessibilityMinimumScaleFactor))
            .foregroundStyle(fg)
            .padding(.horizontal, Self.horizontalPadding)
            .frame(minHeight: Self.visualHeight)
            .background(Capsule().fill(bg))
            .padding(.vertical, verticalPadding)
            .contentShape(Rectangle())
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - WBPressButtonStyle

/// Leaves the label untouched and adds only the press feedback. For tappable wristbands and stacks.
struct WBPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(WBPressModifier(isPressed: configuration.isPressed))
    }
}

// MARK: - ButtonStyle extension sugar

extension ButtonStyle where Self == WBInkButtonStyle {
    static var wbInk: WBInkButtonStyle { .init() }
}

extension ButtonStyle where Self == WBOrangeButtonStyle {
    static var wbOrange: WBOrangeButtonStyle { .init() }
}

extension ButtonStyle where Self == WBDangerButtonStyle {
    static var wbDanger: WBDangerButtonStyle { .init() }
}

extension ButtonStyle where Self == WBFillButtonStyle {
    static var wbFill: WBFillButtonStyle { .init() }
    static var wbWhite: WBFillButtonStyle { .init(background: .white) }
}

extension ButtonStyle where Self == WBTextButtonStyle {
    static var wbTextInk: WBTextButtonStyle { .init(variant: .ink) }
    static var wbTextOrange: WBTextButtonStyle { .init(variant: .orange) }
    static var wbTextPaper: WBTextButtonStyle { .init(variant: .paper) }
}

extension ButtonStyle where Self == WBPressButtonStyle {
    static var wbPress: WBPressButtonStyle { .init() }
}

extension ButtonStyle where Self == WBPillButtonStyle {
    static var wbPill: WBPillButtonStyle { .init() }
}

// MARK: - Previews

private struct ButtonStylesPreview: View {
    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.md) {
                sectionHeader("Enabled")
                enabledButtons
                sectionHeader("Disabled")
                disabledButtons
            }
            .padding(Spacing.lg)
        }
        .background(Color.wbPaper)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .wbType(.overline)
            .textCase(.uppercase)
            .foregroundStyle(Color.wbSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var enabledButtons: some View {
        VStack(spacing: Spacing.sm) {
            Button("I was there") { }.buttonStyle(.wbOrange)
            Button("Continue") { }.buttonStyle(.wbInk)
            Button("Edit") { }.buttonStyle(.wbFill)
            HStack(spacing: Spacing.sm) {
                Button("Log") { }.buttonStyle(.wbPill)
                Button("Follow") { }.buttonStyle(.wbPill)
            }
            Button("Forgot your password?") { }.buttonStyle(.wbTextInk)
            Button("Sign in with orange") { }.buttonStyle(.wbTextOrange)
        }
    }

    private var disabledButtons: some View {
        VStack(spacing: Spacing.sm) {
            Button("I was there") { }.buttonStyle(.wbOrange).disabled(true)
            Button("Continue") { }.buttonStyle(.wbInk).disabled(true)
            Button("Edit") { }.buttonStyle(.wbFill).disabled(true)
            HStack(spacing: Spacing.sm) {
                Button("Log") { }.buttonStyle(.wbPill).disabled(true)
                Button("Follow") { }.buttonStyle(.wbPill).disabled(true)
            }
            Button("Forgot your password?") { }.buttonStyle(.wbTextInk).disabled(true)
            Button("Sign in with orange") { }.buttonStyle(.wbTextOrange).disabled(true)
        }
    }
}

#Preview("Button styles") {
    ButtonStylesPreview()
}

#Preview("Button styles · AX5") {
    ButtonStylesPreview()
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Button styles · Reduce Motion") {
    ButtonStylesPreview()
        .environment(\.wbReduceMotion, true)
}
