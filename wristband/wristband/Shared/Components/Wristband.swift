//
//  Wristband.swift
//  wristband
//
//  Plain in-memory value type for a collected show.
//  Display spec: design/v4/screens/V4System.dc.html lines 52–99.
//
//  This is the pure data shape the view reads. A Supabase schema row will
//  arrive in F0-07 and map into this type. No user references, photo arrays, or notes.
//
//  IMPORTANT: Every wristband must be rendered via WristbandView. Never
//  hand-build a wristband from shapes. See WristbandView.swift file header.
//

import Foundation

/// A collected show. Value type; pure data; no view logic.
struct Wristband: Equatable, Hashable, Sendable {

    /// The event or artist name. Stored in canonical (mixed) case.
    /// `WristbandView` applies `.textCase(.uppercase)` for display.
    let eventName: String

    /// The venue name. Displayed as "Venue · Year" in the band body.
    /// The year is derived from `date` by the view, not by the caller.
    let venueName: String

    /// The show date. Drives the stub (MON / DD) and the subtitle year.
    let date: Date

    /// The user's score, 1–10. `nil` when the show is not yet logged.
    /// The view clamps nothing; callers must pass values in 1…10.
    let score: Int?

    /// The wristband serial number, displayed as "NO. 0024" on the hero.
    /// `nil` hides the serial row. The serial numbering scheme is still
    /// undecided (PROGRESS.md open question 15); the view only renders
    /// what it is handed.
    let serial: Int?

    /// Picks the show's colour and pattern (`BandStyle`). `nil` only for sample bands.
    var eventID: UUID? = nil
}
