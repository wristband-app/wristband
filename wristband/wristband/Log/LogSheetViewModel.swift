//
//  LogSheetViewModel.swift
//  wristband
//
//  Observable state class for the Log sheet (B09).
//  Owns the in-memory draft: score, note, and visibility.
//  No Supabase access in F4-01; persistence lands in F4-02.
//

import SwiftUI

// MARK: - LogVisibility

/// Who can see the user's log entry.
///
/// Raw values match the `wristbands.visibility` CHECK constraint from the F0 migration.
/// Lives in Log/ for now; move to Shared/Models/ when a second consumer appears (F4-02).
enum LogVisibility: String, CaseIterable, Sendable, Equatable {
    case friends  = "friends"
    case everyone = "everyone"

    /// Display label shown in the visibility picker.
    var label: String {
        switch self {
        case .friends:  return "Friends"
        case .everyone: return "Everyone"
        }
    }
}

// MARK: - LogSheetViewModel

/// In-memory draft for the Log sheet. Destroyed when the sheet dismisses.
///
/// Created as `@State` on `LogSheetView`; not shared with any other view.
/// No Supabase access; pure in-memory state management only (F4-01).
@MainActor
@Observable
final class LogSheetViewModel {

    // MARK: - Draft state

    /// The user's score, 0–10. Defaults to 9 (V4Log HTML initial state).
    var score: Int = 9
    /// The user's optional note.
    var note: String = ""
    /// Who can see this log entry. Defaults to `.friends` (V4Log default + DB default).
    var visibility: LogVisibility = .friends

    // MARK: - Mutations

    /// Sets the score, clamped to 0…10.
    ///
    /// Score 0 ("Walked out") is a valid rating; it is not treated as "unset".
    func setScore(_ next: Int) {
        score = min(10, max(0, next))
    }

    /// Increments or decrements the score for VoiceOver adjustable actions.
    ///
    /// Overshooting at 0 or 10 is a no-op (the value stays clamped).
    func adjustScore(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment: setScore(score + 1)
        case .decrement: setScore(score - 1)
        @unknown default: break
        }
    }

    // MARK: - Rating word

    /// Returns the mood word for the given score (0…10).
    ///
    /// Returns `""` for out-of-range values so the view renders an empty `Text("")`.
    /// Pure function; unit-testable without a view host.
    static func ratingWord(for score: Int) -> String {
        let words = [
            "Walked out",    // 0
            "Rough night",   // 1
            "Not for me",    // 2
            "Forgettable",   // 3
            "It was fine",   // 4
            "Decent",        // 5
            "Good night",    // 6
            "Really good",   // 7
            "Great show",    // 8
            "Unreal",        // 9
            "All-time best", // 10
        ]
        guard words.indices.contains(score) else { return "" }
        return words[score]
    }

    // MARK: - Prefill init

    /// Convenience init that seeds the draft from an existing wristband.
    ///
    /// Used by `LogSheetView` when the user re-opens logging for an event they
    /// have already collected. Score is applied through `setScore` so clamping
    /// (0…10) is always enforced.
    convenience init(prefill: LogDraftPrefill) {
        self.init()
        setScore(prefill.score)
        note = prefill.note
        visibility = prefill.visibility
    }

    // MARK: - Draft factory

    /// Builds a `LogDraft` from the current state for the given event.
    func makeDraft(for event: Event) -> LogDraft {
        LogDraft(
            eventID: event.id,
            score: score,
            note: note,
            visibility: visibility
        )
    }
}
