//
//  PendingWristbandWritesStore.swift
//  wristband
//
//  Offline queue for wristband writes (F4-02). Holds the SwiftData ModelContainer,
//  owns an NWPathMonitor, and flushes pending rows to Supabase whenever the network
//  returns, the app foregrounds, or the app launches with pending rows.
//
//  Flush triggers:
//    1. NWPathMonitor reports satisfied after being unsatisfied.
//    2. ScenePhase transitions to .active (observed by AppRootView).
//    3. App launch / first appear of AppRootView.
//
//  User scoping: flush() filters by the current user's ID so user A's pending
//  rows never post under user B's session. Sign-out does NOT drop the queue;
//  it resumes when user A signs back in.
//

import Foundation
import SwiftData
import Network
import Observation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "PendingWristbandWritesStore")

// MARK: - PendingWristbandWritesStore

/// Manages the SwiftData offline queue for wristband writes.
///
/// Create once at app launch (in `wristbandApp`) and inject via `.environment(_:)`.
/// `AppRootView` reads it and calls `flush()` on appear and scene-active transitions.
/// `EventDetailViewModel` calls `enqueue(_:for:)` when a live write fails.
@MainActor
@Observable
final class PendingWristbandWritesStore: PendingWristbandWriting, PendingWristbandDiscarding, PendingWristbandQueueClearing {

    // MARK: - Private state

    // Held strongly: a ModelContext does not retain its container, and a monitor-triggered
    // flush can outlive the owner's reference (deallocated container crashes on save).
    private let container: ModelContainer
    private var modelContext: ModelContext { container.mainContext }
    private let writer: any OwnerScopedWristbandWriter
    private let currentUserIDProvider: @MainActor @Sendable () -> UUID?

    /// A queued log the server refused for good. It stays queued until the user deletes it.
    struct RejectedWrite: Equatable {
        let eventID: UUID
        let score: Int?
        let note: String
    }

    /// Shown once per launch by `AppRootView`.
    var rejectedWrite: RejectedWrite?
    private var announcedRejections: Set<UUID> = []

    /// Coalesce concurrent triggers while remembering a newly signed-in owner.
    private var flushingOwner: UUID?
    private var requestedOwner: UUID?

    // MARK: - NWPathMonitor

    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "wristband.pending.monitor", qos: .utility)
    private var lastPathSatisfied = false

    // MARK: - Init

    /// - Parameters:
    ///   - container: The SwiftData container whose main context holds pending rows.
    ///   - writer: The live `WristbandWriter` used during flush.
    ///   - currentUserIDProvider: Closure that returns the current user's ID.
    ///     Defaults to reading from `SupabaseClientProvider.shared`. Override in
    ///     tests to supply a known UUID without a live Supabase connection.
    ///   - monitorsNetwork: Flush when the network returns. Tests pass `false` so the
    ///     monitor's first path update can't start a flush that races the test's own.
    init(
        container: ModelContainer,
        writer: any OwnerScopedWristbandWriter,
        currentUserIDProvider: @escaping @MainActor @Sendable () -> UUID? = {
            SupabaseClientProvider.shared?.auth.currentUser?.id
        },
        monitorsNetwork: Bool = true
    ) {
        self.container = container
        self.writer = writer
        self.currentUserIDProvider = currentUserIDProvider
        if monitorsNetwork { startMonitor() }
    }

    deinit {
        monitor.cancel()
    }

    // MARK: - PendingWristbandWriting

    /// Enqueues a draft for `(userID, eventID)`, overwriting any existing pending row
    /// for the same pair so that only the latest draft is flushed (at-most-one-row).
    ///
    /// - Throws: if the SwiftData context fails to save. The caller must not claim
    ///   "Saved on this phone" if this throws — the row was not persisted.
    func enqueue(_ draft: LogDraft, for userID: UUID) throws {
        let eventIDValue = draft.eventID
        let userIDValue = userID
        let descriptor = FetchDescriptor<PendingWristbandWrite>(
            predicate: #Predicate { write in
                write.userID == userIDValue && write.eventID == eventIDValue
            }
        )
        if let existing = try modelContext.fetch(descriptor).first {
            // Overwrite the stale draft values in-place.
            if draft.keepsExistingValues {
                // The form started blank: add to the queued draft, don't blank it.
                if let score = draft.score { existing.score = score }
                if !draft.note.isEmpty { existing.note = draft.note }
            } else {
                existing.score = draft.score
                existing.note = draft.note
                existing.visibility = draft.visibility.rawValue
                existing.keepsExistingValues = false
            }
            // Keep revisions distinct even when the system clock stalls or moves backward.
            let nextRevision = existing.enqueuedAt.timeIntervalSinceReferenceDate.nextUp
            existing.enqueuedAt = max(Date(), Date(timeIntervalSinceReferenceDate: nextRevision))
        } else {
            modelContext.insert(PendingWristbandWrite(
                id: UUID(),
                userID: userID,
                eventID: draft.eventID,
                score: draft.score,
                note: draft.note,
                visibility: draft.visibility.rawValue,
                enqueuedAt: Date(),
                keepsExistingValues: draft.keepsExistingValues
            ))
        }
        do {
            try modelContext.save()
        } catch {
            logger.error("PendingWristbandWritesStore enqueue: save failed — draft not persisted: \(error)")
            throw error
        }
    }

    func hasPendingWrite(for eventID: UUID) -> Bool {
        guard let userIDValue = currentUserIDProvider() else { return false }
        let eventIDValue = eventID
        let descriptor = FetchDescriptor<PendingWristbandWrite>(
            predicate: #Predicate { write in
                write.userID == userIDValue && write.eventID == eventIDValue
            }
        )
        return ((try? modelContext.fetchCount(descriptor)) ?? 0) > 0
    }

    // MARK: - PendingWristbandDiscarding

    /// Drops the queued write for `(current user, eventID)` so a later `flush()` cannot
    /// insert a wristband the user just deleted.
    func discard(eventID: UUID) {
        guard let userIDValue = currentUserIDProvider() else { return }
        let eventIDValue = eventID
        let descriptor = FetchDescriptor<PendingWristbandWrite>(
            predicate: #Predicate { write in
                write.userID == userIDValue && write.eventID == eventIDValue
            }
        )
        do {
            for write in try modelContext.fetch(descriptor) { modelContext.delete(write) }
            try modelContext.save()
        } catch {
            logger.error("PendingWristbandWritesStore discard: failed for eventID \(eventID): \(error)")
        }
    }

    // MARK: - PendingWristbandQueueClearing

    /// Drops every queued write for `userID` (account deletion, F10-05).
    func discardAll(for userID: UUID) {
        let userIDValue = userID
        let descriptor = FetchDescriptor<PendingWristbandWrite>(
            predicate: #Predicate { write in write.userID == userIDValue }
        )
        do {
            for write in try modelContext.fetch(descriptor) { modelContext.delete(write) }
            try modelContext.save()
        } catch {
            logger.error("PendingWristbandWritesStore discardAll: failed for userID \(userID): \(error)")
        }
    }

    // MARK: - Flush

    func flushAfterSignIn(for ownerID: UUID) async {
        guard lastPathSatisfied, currentUserIDProvider() == ownerID else { return }
        await flush()
    }

    func flush() async {
        guard var owner = currentUserIDProvider() else { return }
        if let flushingOwner {
            if flushingOwner != owner { requestedOwner = owner }
            return
        }
        defer { flushingOwner = nil }
        while true {
            flushingOwner = owner
            requestedOwner = nil
            await flushRows(for: owner)
            guard let next = requestedOwner, next == currentUserIDProvider() else { return }
            owner = next
        }
    }

    private func flushRows(for userID: UUID) async {
        let userIDValue = userID
        let descriptor = FetchDescriptor<PendingWristbandWrite>(
            predicate: #Predicate { write in write.userID == userIDValue }
        )

        let pendingWrites: [PendingWristbandWrite]
        do {
            pendingWrites = try modelContext.fetch(descriptor)
        } catch {
            logger.error("Pending wristband flush fetch failed: \(error)")
            return
        }

        for write in pendingWrites {
            guard currentUserIDProvider() == userID else { return }
            // A saved delete resets isDeleted but detaches the row (modelContext == nil).
            guard !write.isDeleted, write.modelContext != nil else { continue }
            let draft = LogDraft(
                eventID: write.eventID,
                score: write.score,
                note: write.note,
                visibility: LogVisibility(rawValue: write.visibility) ?? .friends,
                keepsExistingValues: write.keepsExistingValues
            )
            let revision = write.enqueuedAt
            do {
                try await writer.saveKeepingWristband(draft, for: userID)
            } catch {
                guard currentUserIDProvider() == userID else { return }
                guard isWristbandWriteErrorPermanent(error) else {
                    logger.error("Pending wristband flush deferred for eventID \(draft.eventID): \(error)")
                    continue
                }
                logger.error("Pending wristband rejected for eventID \(draft.eventID): \(error)")
                if !write.isDeleted, write.modelContext != nil, write.enqueuedAt == revision,
                   rejectedWrite == nil, announcedRejections.insert(draft.eventID).inserted {
                    rejectedWrite = RejectedWrite(eventID: draft.eventID, score: draft.score, note: draft.note)
                }
                continue
            }
            guard currentUserIDProvider() == userID else { return }
            guard !write.isDeleted, write.modelContext != nil, write.enqueuedAt == revision else { continue }
            modelContext.delete(write)
            do {
                try modelContext.save()
            } catch {
                logger.error("Pending wristband acknowledgment save failed for eventID \(draft.eventID): \(error)")
                modelContext.rollback()
                return
            }
        }
    }

    // MARK: - Private

    private func startMonitor() {
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasUnsatisfied = !self.lastPathSatisfied
                self.lastPathSatisfied = satisfied
                // Only flush on the unsatisfied → satisfied transition to avoid
                // re-flushing every time the monitor replays the current state.
                if satisfied && wasUnsatisfied {
                    await self.flush()
                }
            }
        }
        monitor.start(queue: monitorQueue)
    }
}
