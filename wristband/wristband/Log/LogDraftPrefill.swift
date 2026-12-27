//
//  LogDraftPrefill.swift
//  wristband
//
//  Value type that seeds LogSheetViewModel with an existing wristband's data
//  when the user re-opens logging for an event they have already collected (F4-02).
//

import Foundation

/// Pre-fill values for the Log sheet when editing an existing wristband.
///
/// Created from `ExistingWristband` by `EventDetailViewModel` after a successful
/// prefill fetch. `serial` is kept solely for the hero preview ("NO. 0024") and is
/// never written back to the draft.
struct LogDraftPrefill: Sendable, Equatable {
    /// The existing score, 0–10, or nil when the log is unrated.
    let score: Int?
    /// The existing note. Empty string when the row stored NULL.
    let note: String
    /// The existing visibility setting.
    let visibility: LogVisibility
    /// The server-assigned serial, if any. Only shown in the hero preview.
    let serial: Int?
    /// The wristband's `id`, used to load its photos. nil when unknown.
    var wristbandID: UUID? = nil
    /// The wristband's current photos. nil when they couldn't load, which makes the photo field read-only.
    var photos: [WristbandPhoto]? = []
}
