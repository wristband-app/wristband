//
//  EventDetailViewModelCollectTests.swift
//  wristbandTests
//
//  Unit tests for EventDetailViewModel's collect and prefill logic (F4-02).
//  Uses in-file stubs for all seams; no network calls, no SwiftData on disk.
//
//  Seams under test:
//    - collect(draft:) on the happy path sets lastOutcome == .posted and
//      collectToast?.variant == .success with the expected copy.
//    - collect(draft:) on writer failure enqueues to the stub pending store,
//      sets lastOutcome == .queued, and collectToast?.variant == .error.
//    - collect(draft:) with WristbandWriterError.notConfigured shows the
//      sign-in prompt and does NOT enqueue.
//    - collect(draft:) debounces re-entrant calls while collectInFlight == true.
//    - load() populates prefill when userWristbandReader returns a row.
//    - load() leaves prefill nil when the reader returns nil.
//    - load() leaves prefill nil when the reader throws.
//

import Testing
import Foundation
import Supabase
@testable import wristband

// MARK: - Stubs

private final class StubPendingWritesStore: PendingWristbandWriting, @unchecked Sendable {
    private(set) var enqueuedDrafts: [(draft: LogDraft, userID: UUID)] = []
    var stubbedEnqueueError: Error?
    func enqueue(_ draft: LogDraft, for userID: UUID) throws {
        if let error = stubbedEnqueueError { throw error }
        enqueuedDrafts.append((draft, userID))
    }
}

// Minimal stubs for the other seams (score, friends, saved) so we can build a VM.
private final class StubScoreReader: EventScoreReader, @unchecked Sendable {
    func score(for eventID: UUID) async throws -> EventScore {
        EventScore(avg: 0, count: 0, buckets: Array(repeating: 0, count: 11))
    }
}

private final class StubFriendsReader: FriendsEventWristbandsReader, @unchecked Sendable {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] { [] }
}

private final class StubSavedClient: SavedEventsClient, @unchecked Sendable {
    func isSaved(eventID: UUID) async throws -> Bool { false }
    func setSaved(eventID: UUID, saved: Bool) async throws {}
}

// MARK: - Helpers

private let sampleEventID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
private let sampleUserID  = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

private let sampleEvent = Event(
    id: sampleEventID,
    name: "Test Show",
    venueName: "Test Venue",
    venueCity: "Test City",
    startsAt: Date(timeIntervalSince1970: 1_743_811_200),
    year: 2026,
    source: "test",
    sourceId: "collect-test-1"
)

private let sampleDraft = LogDraft(eventID: sampleEventID, score: 9, note: "Incredible", visibility: .friends)

@MainActor
private func makeVM(
    writer: (any WristbandWriter)? = nil,
    wristbandReader: (any UserWristbandReader)? = nil,
    pendingStore: StubPendingWritesStore? = nil,
    currentUserID: UUID? = sampleUserID
) -> EventDetailViewModel {
    let vm = EventDetailViewModel(
        event: sampleEvent,
        scoreReader: StubScoreReader(),
        friendsReader: StubFriendsReader(),
        savedEventsClient: StubSavedClient(),
        userWristbandReader: wristbandReader ?? StubUserWristbandReader(),
        wristbandWriter: writer ?? StubWristbandWriter(),
        currentUserIDProvider: { currentUserID }
    )
    vm.pendingWritesStore = pendingStore
    return vm
}

// MARK: - Suite

@MainActor
@Suite("EventDetailViewModel — collect and prefill")
struct EventDetailViewModelCollectTests {

    // MARK: - collect — happy path

    @Test("collect on success sets lastOutcome to .posted")
    func collectSuccessSetsPosted() async {
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(vm.lastOutcome == .posted)
    }

    @Test("collect on success sets collectToast to success variant")
    func collectSuccessSetsSuccessToast() async {
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(vm.collectToast?.variant == .success)
    }

    @Test("collect on success shows 'Wristband saved.' message")
    func collectSuccessShowsWristbandSavedMessage() async {
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(vm.collectToast?.message == "Wristband saved.")
    }

    // MARK: - collect — offline / failure path

    @Test("collect on writer failure sets lastOutcome to .queued")
    func collectFailureSetsQueued() async {
        struct NetworkError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.lastOutcome == .queued)
    }

    @Test("collect on writer failure enqueues the draft to the pending store")
    func collectFailureEnqueuesDraft() async {
        struct NetworkError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(store.enqueuedDrafts.count == 1)
        #expect(store.enqueuedDrafts[0].draft == sampleDraft)
        #expect(store.enqueuedDrafts[0].userID == sampleUserID)
    }

    @Test("collect on writer failure sets error variant toast")
    func collectFailureSetsErrorToast() async {
        struct NetworkError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.collectToast?.variant == .error)
        #expect(vm.collectToast?.message == "Saved on this phone. Will post when you're back online.")
    }

    @Test("collect with enqueue save failure shows permanent-error toast and does not set lastOutcome")
    func collectEnqueueSaveFailureShowsErrorToast() async {
        // Scenario: writer throws a transient (network) error so collect tries to enqueue,
        // but enqueue itself throws (SwiftData save failure). Collect must surface
        // "We couldn't save your wristband. Please try again." and must NOT set lastOutcome.
        struct NetworkError: Error {}
        struct SwiftDataSaveError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        store.stubbedEnqueueError = SwiftDataSaveError()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(store.enqueuedDrafts.isEmpty, "enqueue threw before persisting the draft")
        #expect(vm.collectToast?.message == "We couldn't save your wristband. Please try again.")
        #expect(vm.collectToast?.variant == .error)
        #expect(vm.lastOutcome == nil, "no outcome when the draft could not be persisted")
    }

    @Test("collect with permanent writer error shows error toast and does not enqueue")
    func collectPermanentErrorDoesNotEnqueue() async {
        // 42501 = insufficient_privilege (class 42) — classified as permanent.
        let writer = StubWristbandWriter()
        writer.stubbedError = PostgrestError(code: "42501", message: "insufficient privilege")
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(store.enqueuedDrafts.isEmpty, "permanent errors must not enqueue")
        #expect(vm.collectToast?.message == "We couldn't save your wristband. Please try again.")
        #expect(vm.collectToast?.variant == .error)
        #expect(vm.lastOutcome == nil, "permanent errors must not set a lastOutcome")
    }

    // MARK: - collect — notConfigured path

    @Test("collect with notConfigured error shows sign-in prompt and does not enqueue")
    func collectNotConfiguredShowsSignIn() async {
        let writer = StubWristbandWriter()
        writer.stubbedError = WristbandWriterError.notConfigured
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(store.enqueuedDrafts.isEmpty, "must not enqueue when not configured")
        #expect(vm.collectToast?.message == "Please sign in to save a wristband.")
        #expect(vm.lastOutcome == nil)
    }

    @Test("collect with generic network error and no current user shows sign-in prompt and does not enqueue")
    func collectNetworkErrorWithSignedOutUserDoesNotEnqueue() async {
        // Covers the else-branch in collect(_:): writer throws a non-notConfigured error
        // but currentUserIDProvider returns nil (user signed out between tap and response).
        struct NetworkError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store, currentUserID: nil)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(store.enqueuedDrafts.isEmpty, "must not enqueue when no current user ID available")
        #expect(vm.collectToast?.message == "Please sign in to save a wristband.")
        #expect(vm.lastOutcome == nil)
    }

    // MARK: - collect — debounce

    @Test("collect debounces re-entrant calls while collectInFlight == true")
    func collectDebounces() async {
        let writer = StubWristbandWriter()
        writer.sleepDuration = .milliseconds(100)
        let vm = makeVM(writer: writer)

        vm.collect(sampleDraft)
        vm.collect(sampleDraft) // Second call must be ignored
        try? await Task.sleep(for: .milliseconds(200))

        #expect(writer.calls.count == 1, "writer must be called exactly once")
    }

    // MARK: - load — prefill

    @Test("load populates prefill when reader returns a wristband")
    func loadPopulatesPrefill() async throws {
        let reader = StubUserWristbandReader()
        reader.stubbedResult = ExistingWristband(score: 7, note: "Fun night", visibility: "everyone", serial: 12)
        let vm = makeVM(wristbandReader: reader)

        await vm.load()

        let prefill = try #require(vm.prefill, "prefill must be non-nil when reader returns a row")
        #expect(prefill.score == 7)
        #expect(prefill.note == "Fun night")
        #expect(prefill.visibility == .everyone)
        #expect(prefill.serial == 12)
    }

    @Test("load leaves prefill nil when reader returns nil")
    func loadLeavesPrefillNilOnEmptyResult() async {
        let reader = StubUserWristbandReader()
        reader.stubbedResult = nil
        let vm = makeVM(wristbandReader: reader)

        await vm.load()

        #expect(vm.prefill == nil)
    }

    @Test("load leaves prefill nil when reader throws")
    func loadLeavesPrefillNilOnReaderThrow() async {
        struct ReaderError: Error {}
        let reader = StubUserWristbandReader()
        reader.stubbedError = ReaderError()
        let vm = makeVM(wristbandReader: reader)

        await vm.load()

        #expect(vm.prefill == nil)
    }

    @Test("load maps visibility string to LogVisibility, defaulting to .friends on unknown value")
    func loadMapsVisibilityWithFallback() async {
        let reader = StubUserWristbandReader()
        reader.stubbedResult = ExistingWristband(score: 5, note: nil, visibility: "unknown_value", serial: nil)
        let vm = makeVM(wristbandReader: reader)

        await vm.load()

        #expect(vm.prefill?.visibility == .friends, "unknown visibility must fall back to .friends")
    }

    @Test("load maps null note to empty string in prefill")
    func loadMapsNullNoteToEmptyString() async {
        let reader = StubUserWristbandReader()
        reader.stubbedResult = ExistingWristband(score: 8, note: nil, visibility: "friends", serial: nil)
        let vm = makeVM(wristbandReader: reader)

        await vm.load()

        #expect(vm.prefill?.note == "")
    }
}
