//
//  LogDraft.swift
//  wristband
//
//  Plain hand-off value from the Log sheet to the persistence layer (F4-02).
//  Contains no view logic.
//

import Foundation

/// A draft log entry produced by the Log sheet (B09).
///
/// Passed through `LogSheetView.onCollect` when the user taps "Collect wristband".
/// F4-02 picks this up and writes it to Supabase. `note` is not trimmed here;
/// the consumer (F4-02 / server) may trim before persisting.
struct LogDraft: Sendable, Equatable {
    /// The event being logged.
    let eventID: UUID
    /// The user's score, 0–10, or nil when the log is unrated.
    let score: Int?
    /// The user's optional note. Not trimmed in F4-01; F4-02 may trim before persisting.
    let note: String
    /// Who can see this log entry.
    let visibility: LogVisibility
    /// Who the user went with. Nil when the picker never loaded: leave what is stored alone.
    var companions: Set<UUID>? = nil
    /// The check for an existing wristband failed (no signal), so this form started blank. If one
    /// exists, only what the user filled in is written, never the blanks or the default visibility.
    var keepsExistingValues = false
}
