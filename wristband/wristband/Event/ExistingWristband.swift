//
//  ExistingWristband.swift
//  wristband
//
//  Decoded shape returned by UserWristbandReader (F4-02).
//  Used to pre-fill the Log sheet when the user re-opens logging for an event
//  they have already collected.
//

import Foundation

/// The user's own wristband row for a given event, as returned by `UserWristbandReader`.
///
/// `visibility` is kept as a raw `String` so an unexpected server value does not
/// crash the client; callers convert to `LogVisibility(rawValue:) ?? .friends`.
struct ExistingWristband: Sendable, Equatable {
    /// The user's score, 0–10, or nil when the log is unrated.
    let score: Int?
    /// The user's optional note. `nil` if no note was stored.
    let note: String?
    /// Raw visibility string as stored in `wristbands.visibility`.
    let visibility: String
    /// The server-assigned serial number, if any.
    let serial: Int?
    /// `wristbands.id`; nil in stubs that predate photos.
    var id: UUID? = nil
}
