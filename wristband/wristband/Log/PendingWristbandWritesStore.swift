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
    private let writer: any WristbandWriter
    private let currentUserIDProvider: @MainActor @Sendable () -> UUID?

    /// Guards against concurrent flush passes. A re-entrant call returns immediately.
    private var isFlushing = false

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
        writer: any WristbandWriter,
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
        // Fetch the existing row for dedupe. A fetch failure is logged but non-fatal:
        // fall through to insert and attempt a save (best-effort dedupe).
        let existing: PendingWristbandWrite?
        do {
            existing = try modelContext.fetch(descriptor).first
        } catch {
            logger.error("PendingWristbandWritesStore enqueue: fetch failed — skipping dedupe: \(error)")
            existing = nil
        }
        if let existing {
            // Overwrite the stale draft values in-place.
            existing.score = draft.score
            existing.note = draft.note
            existing.visibility = draft.visibility.rawValue
            existing.enqueuedAt = Date()
        } else {
            modelContext.insert(PendingWristbandWrite(
                id: UUID(),
                userID: userID,
                eventID: draft.eventID,
                score: draft.score,
                note: draft.note,
                visibility: draft.visibility.rawValue,
                enqueuedAt: Date()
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

    /// Attempts to post all pending writes for the current user.
    ///
    /// - Skips immediately if another flush is already in progress (`isFlushing`).
    /// - Skips if no user is signed in (`currentUserIDProvider` returns nil).
    /// - Each write that succeeds is removed from the queue; failures are retained
    ///   for the next trigger (no infinite retry loop — only called on transitions).
    func flush() async {
        guard !isFlushing else { return }
        guard let userID = currentUserIDProvider() else { return }

        isFlushing = true
        defer { isFlushing = false }

        let userIDValue = userID
        let descriptor = FetchDescriptor<PendingWristbandWrite>(
            predicate: #Predicate { write in write.userID == userIDValue }
        )

        guard let pendingWrites = try? modelContext.fetch(descriptor), !pendingWrites.isEmpty else {
            return
        }

        for write in pendingWrites {
            // A saved delete resets isDeleted but detaches the row (modelContext == nil).
            guard !write.isDeleted, write.modelContext != nil else { continue }
            let draft = LogDraft(
                eventID: write.eventID,
                score: write.score,
                note: write.note,
                visibility: LogVisibility(rawValue: write.visibility) ?? .friends
            )
            do {
                try await writer.saveKeepingWristband(draft)
                modelContext.delete(write)
                try? modelContext.save()
            } catch {
                if isWristbandWriteErrorPermanent(error) {
                    // Permanent error (constraint / RLS / data exception) — this row
                    // can never succeed; drop it and log so it is visible in Console.
                    logger.error("PendingWristbandWritesStore flush: permanent error for eventID \(draft.eventID) — dropping row: \(error)")
                    modelContext.delete(write)
                    try? modelContext.save()
                } else {
                    // Transient error (network / 5xx / JWT) — retain for the next trigger.
                    logger.error("PendingWristbandWritesStore flush: transient error for eventID \(draft.eventID) — retaining row: \(error)")
                }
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
