//
//  PendingWristbandWrite.swift
//  wristband
//
//  SwiftData model for the local offline queue (F4-02). Rows are created when
//  WristbandWriter.save throws, and deleted after a successful flush.
//
//  SHAPE NOTE — no explicit VersionedSchema. `keepsExistingValues` was added with a default, which
//  SwiftData migrates by itself. Renaming or removing a column needs a migration plan.
//
//  Compound uniqueness (userID + eventID) is enforced in application code
//  (PendingWristbandWritesStore.enqueue) rather than in the schema, because
//  SwiftData's compound-unique support is not reliable enough on iOS 26 to
//  depend on. The app-level dedupe ensures at-most-one pending row per
//  (userID, eventID) pair at flush time.
//

import Foundation
import SwiftData

// MARK: - PendingWristbandWriting

/// The subset of `PendingWristbandWritesStore` that `EventDetailViewModel` needs.
///
/// Defined here (alongside the model) so both the store and unit-test stubs can
/// conform. The view model injects `any PendingWristbandWriting` so tests can
/// supply an in-memory stub without SwiftData.
@MainActor
protocol PendingWristbandWriting: AnyObject {
    /// Enqueues or overwrites a pending write for `(userID, eventID)`.
    /// - Throws: if the underlying SwiftData context fails to persist the row.
    func enqueue(_ draft: LogDraft, for userID: UUID) throws
    /// True while a queued write for `eventID` hasn't synced yet.
    func hasPendingWrite(for eventID: UUID) -> Bool
    /// Drops the queued write for `eventID`, so it can't overwrite a newer save.
    func discard(eventID: UUID)
}

extension PendingWristbandWriting {
    func hasPendingWrite(for eventID: UUID) -> Bool { false }
    func discard(eventID: UUID) {}
}

/// The subset of the store that wristband removal (F4-04) needs.
@MainActor
protocol PendingWristbandDiscarding: AnyObject {
    /// Drops any queued write for (current user, eventID). Best-effort; logs and swallows errors.
    func discard(eventID: UUID)
}

/// The subset of the store that account deletion (F10-05) needs.
@MainActor
protocol PendingWristbandQueueClearing: AnyObject {
    /// Drops every queued write for `userID`. Best-effort; logs and swallows errors.
    func discardAll(for userID: UUID)
}

// MARK: - PendingWristbandWrite

/// A single queued wristband write waiting for a network connection.
///
/// One row per `(userID, eventID)` — application-level dedupe ensures this.
/// `visibility` is stored as a raw string so changes to `LogVisibility` cases
/// don't corrupt existing queued rows.
@Model
final class PendingWristbandWrite {
    var id: UUID
    var userID: UUID
    var eventID: UUID
    var score: Int?
    var note: String
    var visibility: String
    var enqueuedAt: Date
    /// See `LogDraft.keepsExistingValues`.
    var keepsExistingValues: Bool = false

    init(
        id: UUID,
        userID: UUID,
        eventID: UUID,
        score: Int?,
        note: String,
        visibility: String,
        enqueuedAt: Date,
        keepsExistingValues: Bool = false
    ) {
        self.id = id
        self.userID = userID
        self.eventID = eventID
        self.score = score
        self.note = note
        self.visibility = visibility
        self.enqueuedAt = enqueuedAt
        self.keepsExistingValues = keepsExistingValues
    }
}
