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

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = isEnabled ? Self.enabledBackground : Self.disabledBackground
        let fg: Color = isEnabled ? Self.enabledForeground : Self.disabledForeground

        configuration.label
            .wbType(.buttonLabel)
            .foregroundStyle(fg)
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
        case ink, orange
    }

    // MARK: Colour constants

    static let enabledBackground: Color = .clear
    static let disabledBackground: Color = .wbFill
    static let disabledForeground: Color = .wbSecondary

    var enabledForeground: Color {
        switch variant {
        case .ink:    return .wbInk
        case .orange: return .wbOrangeText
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

// MARK: - WBPillButtonStyle

/// Compact Fill-background capsule button. Row actions: Log, Follow, etc.
///
/// Background: `wbFill` (#F4F4F7) · Label: `wbInk` · Visual height: 36pt.
/// Hit area is padded to 44pt minimum via `.padding(.vertical, 4)` +
/// `.contentShape(Rectangle())`.
/// Horizontal content padding: `Spacing.md` (16pt).
/// Source: V4System.dc.html line 146.
struct WBPillButtonStyle: ButtonStyle {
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

    /// Orange row-action pill (white label, 4.15:1 accepted exception), e.g. B02 "Log". V4SearchStart line 35.
    var orange = false

    init(orange: Bool = false) { self.orange = orange }

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = !isEnabled ? Self.disabledBackground : (orange ? .wbOrange : Self.enabledBackground)
        let fg: Color = !isEnabled ? Self.disabledForeground : (orange ? .wbPaper : Self.enabledForeground)
        let verticalPadding = (Self.hitAreaHeight - Self.visualHeight) / 2  // 4pt each side

        configuration.label
            .wbType(.pillLabel)
            .foregroundStyle(fg)
            .padding(.horizontal, Self.horizontalPadding)
            .frame(minHeight: Self.visualHeight)
            .background(Capsule().fill(bg))
            .padding(.vertical, verticalPadding)
            .contentShape(Rectangle())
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

extension ButtonStyle where Self == WBFillButtonStyle {
    static var wbFill: WBFillButtonStyle { .init() }
}

extension ButtonStyle where Self == WBTextButtonStyle {
    static var wbTextInk: WBTextButtonStyle { .init(variant: .ink) }
    static var wbTextOrange: WBTextButtonStyle { .init(variant: .orange) }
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
