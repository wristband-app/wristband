//
//  PendingWristbandWritesStoreTests.swift
//  wristbandTests
//
//  Unit tests for PendingWristbandWritesStore (F4-02).
//  Uses an in-memory ModelContainer — no disk I/O, no Supabase calls.
//
//  Seams under test:
//    - enqueue persists a row to the in-memory store.
//    - Enqueuing the same (userID, eventID) twice replaces the first row.
//    - flush with a succeeding writer removes all matching rows.
//    - flush with a transient writer error retains all rows.
//    - flush with a permanent writer error keeps the row and reports it.
//    - flush ignores rows for a different user.
//    - Re-entrant flush while one is in progress is coalesced.
//

import Testing
import Foundation
import SwiftData
import Supabase
@testable import wristband

// MARK: - Helpers

/// Builds an in-memory ModelContainer for PendingWristbandWrite.
private func makeInMemoryContainer() throws -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    return try ModelContainer(for: PendingWristbandWrite.self, configurations: config)
}

nonisolated private let testUserID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!
private let otherUserID = UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002")!
private let testEventID = UUID(uuidString: "CCCCCCCC-0000-0000-0000-000000000003")!

private func makeDraft(eventID: UUID = testEventID, score: Int = 9) -> LogDraft {
    LogDraft(eventID: eventID, score: score, note: "Test note", visibility: .friends)
}

/// Writer that returns a fixed error (or nil for success) keyed by eventID.
/// Allows one flush pass to exercise different error classes on different rows.
private final class EventIDRoutingWriter: OwnerScopedWristbandWriter, @unchecked Sendable {
    /// Map from eventID → error to throw. Absent entries succeed.
    var errorsByEventID: [UUID: Error] = [:]
    private(set) var calledEventIDs: [UUID] = []

    var onScopedSave: (@MainActor (UUID) async throws -> Void)?

    func save(_ draft: LogDraft, for ownerID: UUID) async throws {
        try await onScopedSave?(ownerID)
        try await save(draft)
    }

    func save(_ draft: LogDraft) async throws {
        calledEventIDs.append(draft.eventID)
        if let error = errorsByEventID[draft.eventID] { throw error }
    }
}

/// The queue row as it shipped before `keepsExistingValues`.
private enum PreviousSchema {
    @Model
    final class PendingWristbandWrite {
        var id: UUID
        var userID: UUID
        var eventID: UUID
        var score: Int?
        var note: String
        var visibility: String
        var enqueuedAt: Date

        init(eventID: UUID) {
            id = UUID()
            userID = UUID()
            self.eventID = eventID
            score = 7
            note = "old"
            visibility = "friends"
            enqueuedAt = Date()
        }
    }
}

// MARK: - Suite

@MainActor
@Suite("PendingWristbandWritesStore")
struct PendingWristbandWritesStoreTests {

    // MARK: - Helpers

    private func makeStore(
        container: ModelContainer,
        writer: any OwnerScopedWristbandWriter = StubWristbandWriter(),
        currentUserID: UUID? = testUserID
    ) -> PendingWristbandWritesStore {
        PendingWristbandWritesStore(
            container: container,
            writer: writer,
            currentUserIDProvider: { currentUserID },
            monitorsNetwork: false
        )
    }

    private func pendingWriteCount(in context: ModelContext) -> Int {
        (try? context.fetchCount(FetchDescriptor<PendingWristbandWrite>())) ?? 0
    }

    // MARK: - ownership

    @Test("the store keeps its container alive after the caller drops it")
    func storeOwnsContainer() async throws {
        weak var weakContainer: ModelContainer?
        let store: PendingWristbandWritesStore = try {
            let container = try makeInMemoryContainer()
            weakContainer = container
            return makeStore(container: container)
        }()
        #expect(weakContainer != nil)
        try store.enqueue(makeDraft(), for: testUserID)
        await store.flush()
        #expect(!store.hasPendingWrite(for: testEventID))
    }

    // MARK: - discard

    @Test("discard removes only the current user's row for that event")
    func discardRemovesOnlyMatchingRow() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)
        let otherEventID = UUID()
        try store.enqueue(makeDraft(), for: testUserID)
        try store.enqueue(makeDraft(eventID: otherEventID), for: testUserID)
        try store.enqueue(makeDraft(), for: otherUserID)

        store.discard(eventID: testEventID)

        let remaining = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(remaining.count == 2)
        #expect(!remaining.contains { $0.userID == testUserID && $0.eventID == testEventID })
    }

    @Test("discard with no signed-in user is a no-op")
    func discardWithoutUserIsNoOp() throws {
        let container = try makeInMemoryContainer()
        try makeStore(container: container).enqueue(makeDraft(), for: testUserID)

        makeStore(container: container, currentUserID: nil).discard(eventID: testEventID)

        #expect(pendingWriteCount(in: container.mainContext) == 1)
    }

    // MARK: - discardAll

    @Test("discardAll removes every row for that user and keeps other users' rows")
    func discardAllRemovesOnlyThatUser() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)
        try store.enqueue(makeDraft(), for: testUserID)
        try store.enqueue(makeDraft(eventID: UUID()), for: testUserID)
        try store.enqueue(makeDraft(), for: otherUserID)

        store.discardAll(for: testUserID)

        let remaining = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.userID == otherUserID)
    }

    @Test("after discardAll, fetched rows fail the flush guard (saved delete detaches them)")
    func discardAllRowsFailFlushGuard() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)
        try store.enqueue(makeDraft(), for: testUserID)
        let fetched = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())

        store.discardAll(for: testUserID)

        let first = try #require(fetched.first)
        #expect(first.isDeleted || first.modelContext == nil)
    }

    // MARK: - enqueue

    @Test("enqueue persists one row for a draft")
    func enqueuePersiststsRow() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)

        try store.enqueue(makeDraft(), for: testUserID)

        #expect(pendingWriteCount(in: container.mainContext) == 1)
    }

    @Test("enqueue stores the correct field values")
    func enqueueStoresCorrectValues() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)
        let draft = LogDraft(eventID: testEventID, score: 7, note: "Loud crowd", visibility: .everyone)

        try store.enqueue(draft, for: testUserID)

        let writes = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(writes.count == 1)
        let write = try #require(writes.first)
        #expect(write.userID == testUserID)
        #expect(write.eventID == testEventID)
        #expect(write.score == 7)
        #expect(write.note == "Loud crowd")
        #expect(write.visibility == "everyone")
    }

    @Test("enqueue with same (userID, eventID) replaces the earlier draft — dedupe")
    func enqueueDeduplicates() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)

        let first  = LogDraft(eventID: testEventID, score: 5, note: "Meh",        visibility: .friends)
        let second = LogDraft(eventID: testEventID, score: 9, note: "Incredible", visibility: .everyone)

        try store.enqueue(first,  for: testUserID)
        try store.enqueue(second, for: testUserID)

        let writes = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(writes.count == 1, "must dedupe to exactly one row")
        let write = try #require(writes.first)
        #expect(write.score == 9,          "second draft's score must win")
        #expect(write.note == "Incredible", "second draft's note must win")
        #expect(write.visibility == "everyone")
    }

    @Test("enqueue different eventIDs for the same user stores two rows")
    func enqueueDifferentEventsStoresTwoRows() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)
        let event2 = UUID()

        try store.enqueue(makeDraft(eventID: testEventID), for: testUserID)
        try store.enqueue(makeDraft(eventID: event2),       for: testUserID)

        #expect(pendingWriteCount(in: container.mainContext) == 2)
    }

    // MARK: - flush — success path

    @Test("flush with succeeding writer removes all rows for the current user")
    func flushSuccessRemovesRows() async throws {
        let container = try makeInMemoryContainer()
        let writer = StubWristbandWriter()
        let store = makeStore(container: container, writer: writer)

        try store.enqueue(makeDraft(), for: testUserID)
        #expect(pendingWriteCount(in: container.mainContext) == 1)

        await store.flush()

        #expect(pendingWriteCount(in: container.mainContext) == 0)
        #expect(writer.calls.count == 1)
    }

    @Test("flush calls writer with the correct draft fields")
    func flushPassesCorrectDraftToWriter() async throws {
        let container = try makeInMemoryContainer()
        let writer = StubWristbandWriter()
        let store = makeStore(container: container, writer: writer)
        let draft = LogDraft(eventID: testEventID, score: 8, note: "Fun show", visibility: .everyone)

        try store.enqueue(draft, for: testUserID)
        await store.flush()

        let call = try #require(writer.calls.first)
        #expect(call.draft.eventID == testEventID)
        #expect(call.draft.score == 8)
        #expect(call.draft.note == "Fun show")
        #expect(call.draft.visibility == .everyone)
    }

    // MARK: - flush — failure paths

    @Test("flush with transient writer error retains all rows")
    func flushTransientErrorRetainsRows() async throws {
        struct TransientError: Error {}
        let container = try makeInMemoryContainer()
        let writer = StubWristbandWriter()
        writer.stubbedError = TransientError()
        let store = makeStore(container: container, writer: writer)

        try store.enqueue(makeDraft(), for: testUserID)
        await store.flush()

        #expect(pendingWriteCount(in: container.mainContext) == 1, "transient error must retain the row")
    }

    @Test("flush with permanent writer error keeps the row and tells the user once")
    func flushPermanentErrorKeepsRow() async throws {
        let container = try makeInMemoryContainer()
        let writer = StubWristbandWriter()
        // 42501 = insufficient_privilege — class 42 is permanent.
        writer.stubbedError = PostgrestError(code: "42501", message: "insufficient privilege")
        let store = makeStore(container: container, writer: writer)
        try store.enqueue(makeDraft(), for: testUserID)

        await store.flush()

        #expect(pendingWriteCount(in: container.mainContext) == 1)
        #expect(store.rejectedWrite == .init(eventID: testEventID, score: 9, note: "Test note"))

        store.rejectedWrite = nil // the alert was dismissed
        await store.flush()
        #expect(store.rejectedWrite == nil, "one alert per launch for each show")

        store.discard(eventID: testEventID)
        #expect(pendingWriteCount(in: container.mainContext) == 0)
    }

    @Test("flush in one pass: a rejected row doesn't stop the next one")
    func flushRejectionDoesNotBlockOthers() async throws {
        let eventA = UUID(), eventB = UUID()
        let container = try makeInMemoryContainer()
        let writer = EventIDRoutingWriter()
        writer.errorsByEventID[eventA] = PostgrestError(code: "42501", message: "insufficient privilege")
        let store = makeStore(container: container, writer: writer)
        try store.enqueue(makeDraft(eventID: eventA), for: testUserID)
        try store.enqueue(makeDraft(eventID: eventB), for: testUserID)

        await store.flush()

        let remaining = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(remaining.map(\.eventID) == [eventA])
        #expect(writer.calledEventIDs.count == 2)
    }

    // MARK: - drafts made without checking for an existing wristband

    @Test("a blank-start draft adds to the queued draft instead of blanking it")
    func blankStartKeepsQueuedValues() throws {
        let container = try makeInMemoryContainer()
        let store = makeStore(container: container)
        try store.enqueue(LogDraft(eventID: testEventID, score: 9, note: "Test note", visibility: .onlyMe), for: testUserID)
        try store.enqueue(LogDraft(eventID: testEventID, score: 4, note: "", visibility: .friends, keepsExistingValues: true), for: testUserID)

        let row = try #require(try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>()).first)
        #expect(row.score == 4)
        #expect(row.note == "Test note")
        #expect(row.visibility == LogVisibility.onlyMe.rawValue)
        #expect(!row.keepsExistingValues, "the queued draft was a full one")
    }

    @Test("logs queued by the previous app version still load")
    func migratesPreviousSchema() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "queue.store")
        do {
            let old = try ModelContainer(for: PreviousSchema.PendingWristbandWrite.self, configurations: ModelConfiguration(url: url))
            old.mainContext.insert(PreviousSchema.PendingWristbandWrite(eventID: testEventID))
            try old.mainContext.save()
        }
        let container = try ModelContainer(for: PendingWristbandWrite.self, configurations: ModelConfiguration(url: url))
        let row = try #require(try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>()).first)
        #expect(row.eventID == testEventID && row.note == "old" && !row.keepsExistingValues)
    }

    // MARK: - flush — user scoping

    @Test("flush ignores rows belonging to a different user")
    func flushIgnoresOtherUsersRows() async throws {
        let container = try makeInMemoryContainer()
        let writer = StubWristbandWriter()
        // Current user is testUserID; enqueue a row for otherUserID.
        let store = makeStore(container: container, writer: writer, currentUserID: testUserID)

        try store.enqueue(makeDraft(), for: otherUserID)
        await store.flush()

        #expect(pendingWriteCount(in: container.mainContext) == 1, "other user's row must not be touched")
        #expect(writer.calls.isEmpty, "writer must not be called for a different user's row")
    }

    @Test("flush with no current user (signed out) does nothing")
    func flushWithNoUserDoesNothing() async throws {
        let container = try makeInMemoryContainer()
        let writer = StubWristbandWriter()
        let store = makeStore(container: container, writer: writer, currentUserID: nil)

        try store.enqueue(makeDraft(), for: testUserID)
        await store.flush()

        #expect(pendingWriteCount(in: container.mainContext) == 1)
        #expect(writer.calls.isEmpty)
    }

    @Test("a changed draft survives acknowledgment of its previous revision", arguments: [false, true])
    func editDuringFlush(permanentRejection: Bool) async throws {
        let container = try makeInMemoryContainer()
        let writer = EventIDRoutingWriter()
        let store = makeStore(container: container, writer: writer)
        try store.enqueue(makeDraft(score: 3), for: testUserID)
        writer.onScopedSave = { owner in
            #expect(owner == testUserID)
            try store.enqueue(makeDraft(score: 8), for: owner)
        }
        if permanentRejection {
            writer.errorsByEventID[testEventID] = PostgrestError(code: "42501", message: "denied")
        }

        await store.flush()
        writer.onScopedSave = nil

        let rows = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(rows.count == 1)
        let row = try #require(rows.first)
        #expect(row.score == 8)
    }

    @Test("switching users stops the old pass and services the new user's flush")
    func switchDuringFlush() async throws {
        @MainActor final class Session { var owner = testUserID }
        let session = Session()
        let container = try makeInMemoryContainer()
        let writer = EventIDRoutingWriter()
        let store = PendingWristbandWritesStore(container: container, writer: writer,
            currentUserIDProvider: { session.owner }, monitorsNetwork: false)
        try store.enqueue(makeDraft(), for: testUserID)
        try store.enqueue(makeDraft(eventID: UUID()), for: testUserID)
        try store.enqueue(makeDraft(), for: otherUserID)
        var owners: [UUID] = []
        writer.onScopedSave = { owner in
            owners.append(owner)
            if owner == testUserID {
                session.owner = otherUserID
                await store.flush()
            }
        }

        await store.flush()
        writer.onScopedSave = nil

        #expect(owners == [testUserID, otherUserID])
        let rows = try container.mainContext.fetch(FetchDescriptor<PendingWristbandWrite>())
        #expect(rows.map(\.userID) == [testUserID, testUserID])
    }

    // MARK: - flush — re-entrance guard

    @Test("re-entrant flush while one is in progress is coalesced (second call is a no-op)")
    func flushReentranceIsCoalesced() async throws {
        let container = try makeInMemoryContainer()
        // A slow writer lets us trigger a second flush while the first is in flight.
        let writer = StubWristbandWriter()
        writer.sleepDuration = .milliseconds(100)
        let store = makeStore(container: container, writer: writer)

        try store.enqueue(makeDraft(), for: testUserID)

        // Start first flush (runs asynchronously).
        async let first = store.flush()
        // Immediately start a second flush — should be coalesced.
        async let second = store.flush()

        await first
        await second

        // The writer must have been called exactly once.
        #expect(writer.calls.count == 1, "writer must not be called twice for the same row")
    }
}
