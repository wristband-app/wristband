//
//  Motion.swift
//  wristband
//
//  Animation and press constants for the Wristband design system.
//  Springs table: .claude/skills/wristband-ui/motion.md
//  Design spec:  design/v4/screens/V4Motion.dc.html (top-right spring table)
//
//  Usage in views:
//    .wbAnimation(Motion.standard, value: someState)
//
//  Never call `.animation(Motion.X, value:)` directly from views — that bypasses
//  the Reduce Motion fallback. Always use `.wbAnimation(_:value:)`.
//

import SwiftUI
import CoreGraphics

// MARK: - Motion namespace

/// Animation and press constants for the Wristband design system.
///
/// **Always use `.wbAnimation(_:value:)` from views.** That modifier reads
/// `accessibilityReduceMotion` and swaps any spring for `Motion.reduced`
/// automatically — calling `.animation(Motion.standard, value:)` directly
/// bypasses the fallback.
///
/// Source of truth: `.claude/skills/wristband-ui/motion.md` Springs table
/// and `design/v4/screens/V4Motion.dc.html` (top-right spring table).
nonisolated enum Motion {

    // MARK: - Numeric constants

    /// Response duration for the standard spring (seconds). V4Motion default: 0.35s.
    static let standardResponse: Double = 0.35
    /// Damping fraction for the standard spring. V4Motion default: 1.0 (critically damped, no overshoot).
    static let standardDamping: Double = 1.0

    /// Response duration for the flick / momentum spring (seconds). V4Motion momentum: 0.30s.
    static let flickResponse: Double = 0.30
    /// Damping fraction for the flick spring. V4Motion momentum: 0.8 (underdamped).
    static let flickDamping: Double = 0.8

    /// Response duration for the arrival spring (seconds). V4Motion arrival: 0.40s.
    static let arrivalResponse: Double = 0.40
    /// Damping fraction for the arrival spring. V4Motion arrival: 0.8 (underdamped, one overshoot).
    static let arrivalDamping: Double = 0.8

    /// Duration for the Reduce Motion cross-fade (seconds).
    static let reducedDuration: TimeInterval = 0.2

    /// Duration for button press feedback (seconds).
    static let pressDuration: TimeInterval = 0.1

    /// Scale applied to a button during a press (normal mode).
    static let pressScale: CGFloat = 0.97

    /// Opacity applied during a button press under Reduce Motion (instead of scale).
    static let pressOpacityReduced: Double = 0.7

    // MARK: - Animation statics

    /// Default spring for most transitions. Critically damped — no overshoot.
    /// Equivalent to `.spring(response: 0.35, dampingFraction: 1.0)`.
    static let standard: Animation = .spring(response: standardResponse, dampingFraction: standardDamping)

    /// Spring for settling after a flick or swipe release. Slightly underdamped.
    /// Pass gesture velocity via `.spring(response:dampingFraction:blendDuration:)` when available.
    /// Equivalent to `.spring(response: 0.30, dampingFraction: 0.8)`.
    static let flick: Animation = .spring(response: flickResponse, dampingFraction: flickDamping)

    /// Spring for the collected-wristband arrival (one-shot per collect). One overshoot for
    /// a tactile landing feel.
    /// Equivalent to `.spring(response: 0.40, dampingFraction: 0.8)`.
    static let arrival: Animation = .spring(response: arrivalResponse, dampingFraction: arrivalDamping)

    /// Fallback animation when Reduce Motion is enabled. Replaces all springs and flights.
    /// Equivalent to `.easeInOut(duration: 0.2)`.
    ///
    /// - Note: Haptics are **not** replaced by this — they fire regardless of `accessibilityReduceMotion`.
    ///   Per the skill: "Flights and springs become 0.2s cross-fades. Haptics and status text stay."
    static let reduced: Animation = .easeInOut(duration: reducedDuration)

    /// The slow breathing of loading placeholders, the only animation that loops.
    static let skeleton: Animation = .easeInOut(duration: 0.8)

    // MARK: - Reduce Motion resolver

    /// Returns `reduced` when `reduceMotion` is `true`; otherwise returns `animation` unchanged.
    ///
    /// This pure function is unit-testable without a SwiftUI host. Views should use
    /// `.wbAnimation(_:value:)` which reads `@Environment(\.accessibilityReduceMotion)`
    /// and delegates here.
    ///
    /// - Note: This function affects visual motion only. Haptics are intentionally unaffected;
    ///   do not guard `.sensoryFeedback(_:trigger:)` calls behind `reduceMotion`.
    static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? reduced : animation
    }
}

// MARK: - Custom environment key for Reduce Motion

extension EnvironmentValues {
    /// Writable override for Reduce Motion used by `.wbAnimation(_:value:)`.
    ///
    /// In production, leave this at its default (`false`); the modifier also reads
    /// the system `accessibilityReduceMotion` key. Set this to `true` in SwiftUI
    /// previews to simulate Reduce Motion without requiring a system-level setting —
    /// `\.accessibilityReduceMotion` is read-only in iOS 26 and cannot be set via
    /// `.environment(_:_:)`.
    ///
    /// Example:
    /// ```swift
    /// #Preview("Reduce Motion") {
    ///     MyView()
    ///         .environment(\.wbReduceMotion, true)
    /// }
    /// ```
    @Entry var wbReduceMotion: Bool = false
}

// MARK: - .wbAnimation view modifier

extension View {
    /// Applies `animation` to this view, automatically swapping it for `Motion.reduced` when
    /// `accessibilityReduceMotion` or `\.wbReduceMotion` is enabled.
    ///
    /// This is the **recommended** way to animate from any view. Never call
    /// `.animation(Motion.X, value:)` directly — that bypasses the Reduce Motion fallback.
    ///
    /// - Parameters:
    ///   - animation: The desired spring or easing. Typically one of `Motion.standard`, `.flick`,
    ///     or `.arrival`. Press animations may use `.easeOut(duration: Motion.pressDuration)`.
    ///   - value: The `Equatable` state value whose changes trigger the animation.
    func wbAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(MotionAnimationModifier(animation: animation, value: value))
    }
}

// MARK: - Movement that Reduce Motion removes

extension View {
    /// A scale that answers something (picked, dragged, arrived). Stays at 1 under Reduce Motion,
    /// where `.wbAnimation` alone would only slow the movement down.
    func wbMotionScale(_ scale: CGFloat, anchor: UnitPoint = .center) -> some View {
        modifier(MotionTransformModifier(scale: scale, anchor: anchor, degrees: 0))
    }

    /// A turn that answers something. Stays at 0 under Reduce Motion.
    func wbMotionRotation(_ degrees: Double) -> some View {
        modifier(MotionTransformModifier(scale: 1, anchor: .center, degrees: degrees))
    }
}

private struct MotionTransformModifier: ViewModifier {
    let scale: CGFloat
    let anchor: UnitPoint
    let degrees: Double
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    func body(content: Content) -> some View {
        let still = systemReduceMotion || reduceMotionOverride
        content
            .scaleEffect(still ? 1 : scale, anchor: anchor)
            .rotationEffect(.degrees(still ? 0 : degrees))
    }
}

/// Grows in while fading; only fades under Reduce Motion.
struct PopTransition: Transition {
    let scale: CGFloat
    let anchor: UnitPoint

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .wbMotionScale(phase.isIdentity ? 1 : scale, anchor: anchor)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension Transition where Self == PopTransition {
    static func wbPop(_ scale: CGFloat, anchor: UnitPoint = .center) -> PopTransition {
        PopTransition(scale: scale, anchor: anchor)
    }
}

// MARK: - Private modifier

private struct MotionAnimationModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    let animation: Animation
    let value: Value

    func body(content: Content) -> some View {
        content
            .animation(Motion.resolved(animation, reduceMotion: reduceMotion), value: value)
    }
}
