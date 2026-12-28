//
//  EventDetailViewModelCollectTests.swift
//  wristbandTests
//
//  Unit tests for EventDetailViewModel's collect and prefill logic (F4-02 / F4-03).
//  Uses in-file stubs for all seams; no network calls, no SwiftData on disk.
//
//  Seams under test (F4-03 updates):
//    - collect(draft:) on the happy path sets lastOutcome == .posted,
//      collectedWristband != nil, and collectToast == nil (no success toast; Reveal handles it).
//    - collect(draft:) on writer failure enqueues to the stub pending store,
//      sets lastOutcome == .queued, collectedWristband != nil, and collectToast == nil
//      (no offline toast; Reveal shows the offline message instead).
//    - collect(draft:) with WristbandWriterError.notConfigured shows the
//      sign-in prompt toast, leaves lastOutcome == nil, and collectedWristband == nil.
//    - collect(draft:) with a permanent error shows an error toast, leaves
//      lastOutcome == nil, and collectedWristband == nil.
//    - clearRevealState() nils both lastOutcome and collectedWristband.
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
    var hasQueued = false
    private(set) var discardedEventIDs: [UUID] = []
    func hasPendingWrite(for eventID: UUID) -> Bool { hasQueued }
    func discard(eventID: UUID) { discardedEventIDs.append(eventID) }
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
nonisolated private let sampleUserID  = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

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

    @Test("collect on success sets collectedWristband")
    func collectSuccessSetsCollectedWristband() async {
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(vm.collectedWristband != nil, "collectedWristband must be set on success (F4-03 AC-6)")
    }

    @Test("collect on success sets collectToast to nil (no success toast — Reveal handles it)")
    func collectSuccessSetsNoToast() async {
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(vm.collectToast == nil, "collectToast must be nil on success path (F4-03 AC-6)")
    }

    // MARK: - collect — offline / failure path

    @Test("a transient error without a queue shows an error and leaves Reveal closed")
    func missingQueueShowsError() async throws {
        let writer = StubWristbandWriter()
        writer.stubbedError = URLError(.notConnectedToInternet)
        let vm = makeVM(writer: writer)
        let task = try #require(vm.collect(sampleDraft))
        await task.value
        #expect(vm.collectToast?.variant == .error)
        #expect(vm.lastOutcome == nil)
        #expect(vm.collectedWristband == nil)
    }

    @Test("saving without photos refreshes the next edit's prefill")
    func collectRefreshesPrefill() async throws {
        let reader = StubUserWristbandReader()
        let vm = makeVM(wristbandReader: reader)
        await vm.load()
        reader.stubbedResult = ExistingWristband(score: sampleDraft.score, note: sampleDraft.note,
                                                visibility: "friends", serial: 12)
        let task = try #require(vm.collect(sampleDraft))
        await task.value
        let prefill = try #require(vm.prefill)
        #expect(prefill.note == sampleDraft.note)
        #expect(prefill.serial == 12)
    }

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

    @Test("collect on writer failure sets collectToast to nil (no offline toast — Reveal handles it)")
    func collectFailureSetsNoToast() async {
        struct NetworkError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.collectToast == nil, "collectToast must be nil on queued path (F4-03 AC-6)")
    }

    @Test("collect on writer failure sets collectedWristband")
    func collectFailureSetsCollectedWristband() async {
        struct NetworkError: Error {}
        let writer = StubWristbandWriter()
        writer.stubbedError = NetworkError()
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.collectedWristband != nil, "collectedWristband must be set on queued path (F4-03 AC-6)")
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
        #expect(vm.lastOutcome == nil, "no outcome when the draft could not be persisted (F4-03 AC-8)")
        #expect(vm.collectedWristband == nil, "collectedWristband must be nil on enqueue-failed path (F4-03 AC-8)")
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
        #expect(vm.lastOutcome == nil, "permanent errors must not set a lastOutcome (F4-03 AC-8)")
        #expect(vm.collectedWristband == nil, "permanent errors must not set collectedWristband (F4-03 AC-8)")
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
        #expect(vm.lastOutcome == nil, "lastOutcome must remain nil on notConfigured (F4-03 AC-7)")
        #expect(vm.collectedWristband == nil, "collectedWristband must be nil on notConfigured (F4-03 AC-7)")
    }

    // MARK: - collect — notConfigured toast variant (AC-7)

    @Test("collect with notConfigured error sets collectToast variant to .error")
    func collectNotConfiguredToastVariantIsError() async {
        // AC-7: collectToast?.variant == .error on the notConfigured path.
        // The existing test checks the message; this test pins the variant.
        let writer = StubWristbandWriter()
        writer.stubbedError = WristbandWriterError.notConfigured
        let store = StubPendingWritesStore()
        let vm = makeVM(writer: writer, pendingStore: store)

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.collectToast?.variant == .error,
                "collectToast must be .error variant on notConfigured path (F4-03 AC-7)")
    }

    // MARK: - collect — collectedWristband content (AC-6)

    @Test("collect on success builds collectedWristband from draft score and event metadata")
    func collectSuccessWristbandHasCorrectContent() async {
        // AC-6: "built from the draft + event". Verifies score, eventName, venueName
        // and that serial is nil when no prefill exists (new collect path, A5).
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        let wb = vm.collectedWristband
        #expect(wb?.score == sampleDraft.score,
                "collectedWristband.score must match draft.score (F4-03 AC-6)")
        #expect(wb?.eventName == sampleEvent.name,
                "collectedWristband.eventName must match event.name (F4-03 AC-6)")
        #expect(wb?.venueName == sampleEvent.venueName,
                "collectedWristband.venueName must match event.venueName (F4-03 AC-6)")
        #expect(wb?.serial == nil,
                "collectedWristband.serial must be nil on new collect (no prefill, F4-03 A5)")
    }

    @Test("collect on success uses serial from prefill when editing an existing wristband")
    func collectSuccessWristbandUsesSerialFromPrefill() async {
        // AC-6 edit path: when the user edits an existing wristband, the serial is
        // available from prefill (SupabaseUserWristbandReader returned an existing row
        // with a serial). The collectedWristband must carry that serial so RevealView
        // can show "WRISTBAND NO. 0042" in the overline.
        let reader = StubUserWristbandReader()
        reader.stubbedResult = ExistingWristband(score: 8, note: "Fun", visibility: "friends", serial: 42)
        let vm = makeVM(wristbandReader: reader)

        // load() populates vm.prefill (which carries serial: 42).
        await vm.load()
        #expect(vm.prefill?.serial == 42, "Precondition: prefill must carry the serial after load()")

        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        #expect(vm.collectedWristband?.serial == 42,
                "collectedWristband.serial must be carried from prefill on the edit path (F4-03 AC-6/A5)")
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

    // MARK: - clearRevealState

    @Test("clearRevealState nils both lastOutcome and collectedWristband")
    func clearRevealStateNilsBoth() async {
        let vm = makeVM()
        vm.collect(sampleDraft)
        try? await Task.sleep(for: .milliseconds(50))

        // Precondition: collect has set both values.
        #expect(vm.lastOutcome == .posted)
        #expect(vm.collectedWristband != nil)

        vm.clearRevealState()

        #expect(vm.lastOutcome == nil, "clearRevealState must nil lastOutcome (F4-03 AC-5)")
        #expect(vm.collectedWristband == nil, "clearRevealState must nil collectedWristband (F4-03 AC-5)")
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

    @Test("lookup finds a wristband: prefill set, no toast")
    func lookupFindsWristband() async {
        let reader = StubUserWristbandReader()
        reader.stubbedResult = ExistingWristband(score: 7, note: "n", visibility: "friends", serial: 12)
        let vm = makeVM(wristbandReader: reader)
        await vm.load()
        #expect(vm.prefill != nil)
        #expect(!vm.prefillLookupFailed)
        #expect(vm.collectToast == nil)
    }

    @Test("lookup finds nothing: no prefill")
    func lookupFindsNothing() async {
        let vm = makeVM(wristbandReader: StubUserWristbandReader())
        await vm.load()
        #expect(vm.prefill == nil)
        #expect(!vm.prefillLookupFailed)
    }

    @Test("reloading after a failed lookup resets the failure flag")
    func reloadResetsLookupFailure() async {
        struct NetworkError: Error {}
        let reader = StubUserWristbandReader()
        reader.stubbedError = NetworkError()
        let vm = makeVM(wristbandReader: reader)
        await vm.load()
        reader.stubbedError = nil
        await vm.load()
        #expect(!vm.prefillLookupFailed)
    }

    @Test("the log sheet waits for the first load")
    func logSheetWaitsForLoad() async {
        let vm = makeVM(wristbandReader: StubUserWristbandReader())
        #expect(!(await vm.prepareLogSheet()))
        await vm.load()
        #expect(await vm.prepareLogSheet())
    }

    @Test("failed lookup: retry success opens with prefill")
    func retrySuccessPrefills() async {
        struct NetworkError: Error {}
        let reader = StubUserWristbandReader()
        reader.stubbedError = NetworkError()
        let vm = makeVM(wristbandReader: reader)
        await vm.load()

        reader.stubbedError = nil
        reader.stubbedResult = ExistingWristband(score: 9, note: "n", visibility: "friends", serial: 3)
        #expect(await vm.prepareLogSheet())
        #expect(vm.prefill?.score == 9)
        #expect(reader.queriedEventIDs.count == 2)
    }

    @Test("no signal: the sheet still opens, and the draft can't blank an existing wristband", arguments: [true, false])
    func failedLookupStillLogs(lookupFails: Bool) async throws {
        struct NetworkError: Error {}
        let reader = StubUserWristbandReader()
        if lookupFails { reader.stubbedError = NetworkError() }
        let writer = StubWristbandWriter()
        let vm = makeVM(writer: writer, wristbandReader: reader)
        await vm.load()
        #expect(await vm.prepareLogSheet())
        #expect(vm.collectToast == nil)

        await vm.collect(LogDraft(eventID: vm.event.id, score: 8, note: "", visibility: .friends))?.value
        #expect(try #require(writer.calls.last).draft.keepsExistingValues == lookupFails)
    }

    @Test("a save reconciles the older queued draft: merged after a failed lookup, dropped otherwise", arguments: [true, false])
    func saveReconcilesQueuedDraft(lookupFails: Bool) async {
        struct NetworkError: Error {}
        let reader = StubUserWristbandReader()
        if lookupFails { reader.stubbedError = NetworkError() }
        let store = StubPendingWritesStore()
        store.hasQueued = true
        let vm = makeVM(wristbandReader: reader, pendingStore: store)
        await vm.load()

        await vm.collect(LogDraft(eventID: vm.event.id, score: 8, note: "", visibility: .friends))?.value

        #expect(store.enqueuedDrafts.map(\.draft.score) == (lookupFails ? [8] : []))
        #expect(store.discardedEventIDs == (lookupFails ? [] : [vm.event.id]))
    }

    @Test("double tap during a retry runs the lookup once")
    func doubleTapRunsLookupOnce() async {
        struct NetworkError: Error {}
        let reader = GatedUserWristbandReader()
        reader.stubbedError = NetworkError()
        let vm = makeVM(wristbandReader: reader)
        await vm.load()
        reader.stubbedError = nil
        reader.shouldSuspend = true

        async let first = vm.prepareLogSheet()
        while reader.queriedEventIDs.count < 2 { await Task.yield() }
        let second = await vm.prepareLogSheet()
        reader.release()
        #expect(!second)
        #expect(await first)
        #expect(reader.queriedEventIDs.count == 2)
    }

    @Test("isRetryingLookup is true while a retry is in flight and false after")
    func isRetryingLookupDuringRetry() async {
        struct NetworkError: Error {}
        let reader = GatedUserWristbandReader()
        reader.stubbedError = NetworkError()
        let vm = makeVM(wristbandReader: reader)
        await vm.load()
        #expect(!vm.isRetryingLookup)
        reader.stubbedError = nil
        reader.shouldSuspend = true

        async let retry = vm.prepareLogSheet()
        while reader.queriedEventIDs.count < 2 { await Task.yield() }
        #expect(vm.isRetryingLookup)
        reader.release()
        #expect(await retry)
        #expect(!vm.isRetryingLookup)
    }

    @Test("isRetryingLookup resets after a retry that fails again")
    func isRetryingLookupResetsAfterFailure() async {
        struct NetworkError: Error {}
        let reader = StubUserWristbandReader()
        reader.stubbedError = NetworkError()
        let vm = makeVM(wristbandReader: reader)
        await vm.load()
        #expect(await vm.prepareLogSheet())
        #expect(!vm.isRetryingLookup)
        #expect(vm.prefillLookupFailed)
    }
}

/// Suspends `myWristband` until `release()` so a test can tap again mid-retry.
private final class GatedUserWristbandReader: UserWristbandReader, @unchecked Sendable {
    var stubbedError: Error?
    var shouldSuspend = false
    private(set) var queriedEventIDs: [UUID] = []
    private var continuation: CheckedContinuation<Void, Never>?

    func myWristband(for eventID: UUID) async throws -> ExistingWristband? {
        queriedEventIDs.append(eventID)
        if let error = stubbedError { throw error }
        if shouldSuspend { await withCheckedContinuation { continuation = $0 } }
        return nil
    }

    func release() { continuation?.resume(); continuation = nil }
}
