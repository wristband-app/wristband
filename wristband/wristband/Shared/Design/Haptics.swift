//
//  Haptics.swift
//  wristband
//
//  Haptic feedback constants for the Wristband design system.
//  Exactly four feedbacks; `selection` serves rating steps, Explore pin selection and filter changes; light impact also marks "I'm going".
//  Moment table: .claude/skills/wristband-ui/motion.md (Haptics section)
//  Design spec:  design/v4/screens/V4Motion.dc.html ("Haptic" column)
//
//  Usage:
//    .sensoryFeedback(Haptics.land(), trigger: wristbandLanded)
//
//  Haptics are intentionally **not** gated by accessibilityReduceMotion.
//  Per the skill: "Flights and springs become 0.2s cross-fades. Haptics and status text stay."
//  Do not add a reduceMotion guard around .sensoryFeedback(_:trigger:) calls.
//

import SwiftUI

// MARK: - Haptics namespace

/// Haptic feedback constants for the Wristband design system.
///
/// These are declarative values, not side-effects. Pass them to
/// `.sensoryFeedback(_:trigger:)` on the view that owns the triggering state.
///
/// **Exactly four feedbacks are allowed** (`selection` is shared by rating steps, Explore pin
/// selection and filter changes, approved 2026-12-01; date picks 2026-12-02, #170). Do not add haptics for taps, toggles,
/// errors, or scrolling. See `.claude/skills/wristband-ui/motion.md` Haptics table.
enum Haptics {

    /// Fires when the collected wristband arrives (end of the arrival animation).
    ///
    /// V4Motion: "Success on the frame it lands" — `SensoryFeedback.success`.
    static func land() -> SensoryFeedback { .success }

    /// Fires on each discrete step of a rating slider, when an Explore map pin is selected and when
    /// an Explore filter changes (a type toggle or a date pick).
    ///
    /// V4Motion: "Selection tick per step" — `SensoryFeedback.selection`.
    static func selection() -> SensoryFeedback { .selection }

    /// Fires when a sheet is presented or a navigation stack push completes.
    ///
    /// V4Motion: "Light on present" — `SensoryFeedback.impact(weight: .light)`.
    ///
    /// - Note: Uses `.impact(weight: .light)` (maps to UIKit's `.light` style), not
    ///   `.impact(flexibility: .soft)` which produces a different, softer feel.
    static func sheetOpen() -> SensoryFeedback { .impact(weight: .light) }

    /// Fires when a delete action is committed (not when the confirmation appears).
    ///
    /// V4Motion: "Warning on commit" — `SensoryFeedback.warning`.
    static func delete() -> SensoryFeedback { .warning }

    /// Fires when "I'm going" turns on in Explore's event detail (approved 2026-12-02). Same light
    /// impact as `sheetOpen`: still four kinds of feedback, with one more moment for the light impact.
    static func going() -> SensoryFeedback { .impact(weight: .light) }
}
