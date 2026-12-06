//
//  WristbandWriterTests.swift
//  wristbandTests
//
//  Protocol-conformance scaffolding for WristbandWriter (F4-02).
//  No live Supabase calls. The nil-client path is tested here; the live
//  insert-then-update path is verified manually on-device (see spec §Manual).
//
//  Mirrors EventRequestWriterTests structure.
//

import Testing
import Foundation
import Supabase
@testable import wristband

// MARK: - Stub conformance

/// Minimal in-process `WristbandWriter` used by other test suites.
///
/// Records every `save` call so callers can assert how many times it was invoked
/// and with which drafts. Can throw a stubbed error on demand.
final class StubWristbandWriter: OwnerScopedWristbandWriter, @unchecked Sendable {

    struct RecordedCall {
        let draft: LogDraft
    }

    private(set) var calls: [RecordedCall] = []
    var stubbedError: Error?

    // Optional delay so callers can verify collectInFlight mid-flight.
    var sleepDuration: Duration = .zero

    func save(_ draft: LogDraft, for ownerID: UUID) async throws {
        try await save(draft)
    }

    func save(_ draft: LogDraft) async throws {
        calls.append(RecordedCall(draft: draft))
        if sleepDuration > .zero {
            try? await Task.sleep(for: sleepDuration)
        }
        if let error = stubbedError { throw error }
    }
}

// MARK: - Suite

@Suite("WristbandWriter")
struct WristbandWriterTests {

    @Test("SupabaseWristbandWriter with nil client throws notConfigured")
    func nilClientThrowsNotConfigured() async {
        let writer = SupabaseWristbandWriter(client: nil)
        let draft = LogDraft(eventID: UUID(), score: 9, note: "", visibility: .friends)
        await #expect(throws: WristbandWriterError.notConfigured) {
            try await writer.save(draft)
        }
    }

    @Test("SupabaseWristbandWriter with nil client throws notConfigured on delete")
    func nilClientDeleteThrowsNotConfigured() async {
        let writer = SupabaseWristbandWriter(client: nil)
        await #expect(throws: WristbandWriterError.notConfigured) {
            try await writer.delete(wristbandID: UUID())
        }
    }

    @Test("StubWristbandWriter records the save call with the given draft")
    func stubRecordsSaveCall() async throws {
        let stub = StubWristbandWriter()
        let eventID = UUID()
        let draft = LogDraft(eventID: eventID, score: 8, note: "Great show", visibility: .everyone)
        try await stub.save(draft)

        #expect(stub.calls.count == 1)
        #expect(stub.calls[0].draft.eventID == eventID)
        #expect(stub.calls[0].draft.score == 8)
        #expect(stub.calls[0].draft.note == "Great show")
        #expect(stub.calls[0].draft.visibility == .everyone)
    }

    @Test("StubWristbandWriter propagates stubbedError")
    func stubPropagatesError() async {
        struct TestError: Error {}
        let stub = StubWristbandWriter()
        stub.stubbedError = TestError()
        let draft = LogDraft(eventID: UUID(), score: 9, note: "", visibility: .friends)
        await #expect(throws: TestError.self) {
            try await stub.save(draft)
        }
    }

    @Test("StubWristbandWriter records multiple calls")
    func stubRecordsMultipleCalls() async throws {
        let stub = StubWristbandWriter()
        let draft1 = LogDraft(eventID: UUID(), score: 7, note: "First", visibility: .friends)
        let draft2 = LogDraft(eventID: UUID(), score: 9, note: "Second", visibility: .everyone)
        try await stub.save(draft1)
        try await stub.save(draft2)
        #expect(stub.calls.count == 2)
    }
}

// MARK: - isWristbandWriteErrorPermanent

@Suite("isWristbandWriteErrorPermanent")
struct WriteErrorClassifierTests {

    @Test("PostgrestError with class-22 SQLSTATE is permanent")
    func class22IsPermanent() {
        let error = PostgrestError(code: "22001", message: "data exception")
        #expect(isWristbandWriteErrorPermanent(error))
    }

    @Test("PostgrestError with class-23 SQLSTATE is permanent")
    func class23IsPermanent() {
        let error = PostgrestError(code: "23514", message: "check violation")
        #expect(isWristbandWriteErrorPermanent(error))
    }

    @Test("PostgrestError with class-42 SQLSTATE is permanent")
    func class42IsPermanent() {
        let error = PostgrestError(code: "42501", message: "insufficient privilege")
        #expect(isWristbandWriteErrorPermanent(error))
    }

    @Test("PostgrestError with PGRST code is transient")
    func pgrstCodeIsTransient() {
        // PGRST3xx are JWT / auth errors — transient.
        let error = PostgrestError(code: "PGRST301", message: "JWT expired")
        #expect(!isWristbandWriteErrorPermanent(error))
    }

    @Test("PostgrestError with nil code is transient")
    func nilCodeIsTransient() {
        let error = PostgrestError(code: nil, message: "unknown error")
        #expect(!isWristbandWriteErrorPermanent(error))
    }

    @Test("Non-PostgrestError is transient")
    func nonPostgrestErrorIsTransient() {
        struct NetworkError: Error {}
        #expect(!isWristbandWriteErrorPermanent(NetworkError()))
    }

    @Test("URLError (network unreachable) is transient")
    func urlErrorIsTransient() {
        // URLError is not a PostgrestError, so the classifier must return false.
        // This covers the common offline / connection-lost path.
        let error = URLError(.notConnectedToInternet)
        #expect(!isWristbandWriteErrorPermanent(error))
    }

    @Test("PostgrestError with code 23505 is classified permanent (class 23), but writer catches it before it propagates")
    func class23Code23505IsClassifiedPermanent() {
        // 23505 (unique_violation) starts with "23" — class 23 — so the classifier
        // returns true. In production SupabaseWristbandWriter converts 23505 to an
        // UPDATE and never lets the error escape, so the queue never sees this code.
        // This test documents the invariant: if 23505 somehow escaped the writer it
        // would be treated as permanent (dropped, not retried forever).
        let error = PostgrestError(code: "23505", message: "unique_violation")
        #expect(isWristbandWriteErrorPermanent(error))
    }
}
