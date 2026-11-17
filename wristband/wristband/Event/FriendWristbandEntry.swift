//
//  FriendWristbandEntry.swift
//  wristband
//
//  Value type for a friend's wristband + owner profile (F3-01).
//  Pure data; no view logic; no Supabase SDK import.
//

import Foundation

/// A friend's wristband entry for the event-detail Friends section.
///
/// Combines the wristband's score and note with the owning profile's display info.
struct FriendWristbandEntry: Identifiable, Sendable {
    /// Profile ID of the wristband owner.
    let ownerID: UUID
    /// Display name from `profiles.display_name`; falls back to `username` when nil.
    let displayName: String
    /// Username without the `@` prefix.
    let username: String
    /// Remote URL for the owner's avatar image. `nil` until F7 avatar upload lands.
    let avatarURL: URL?
    /// Score (0–10) the friend gave this event.
    let score: Int
    /// The friend's note on the wristband. `nil` or empty → show "No note" in the UI.
    let note: String?

    var id: UUID { ownerID }
}
