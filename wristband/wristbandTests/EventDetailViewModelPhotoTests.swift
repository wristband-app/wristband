//
//  EventDetailViewModelPhotoTests.swift
//  wristbandTests
//
//  DF-2c: collect with photo changes, and the prefill photo wiring.
//

import Testing
import Foundation
@testable import wristband

private struct PhotoTestError: Error {}
private struct OfflineError: Error {}

private struct ScoreStub: EventScoreReader {
    func score(for eventID: UUID) async throws -> EventScore { EventScore(avg: 0, count: 0, buckets: []) }
}
private struct FriendsStub: FriendsEventWristbandsReader {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] { [] }
}
private struct SavedStub: SavedEventsClient {
    func isSaved(eventID: UUID) async throws -> Bool { false }
    func setSaved(eventID: UUID, saved: Bool) async throws {}
}
private final class QueueStub: PendingWristbandWriting, @unchecked Sendable {
    var count = 0
    func enqueue(_ draft: LogDraft, for userID: UUID) throws { count += 1 }
}

private let wristbandID = UUID()
private let ownerID = UUID()
private let event = Event(
    id: UUID(), name: "Show", venueName: "Venue", venueCity: nil,
    startsAt: Date(timeIntervalSince1970: 1_743_811_200), year: 2026, source: "test", sourceId: "photo-1"
)
private func draft() -> LogDraft { LogDraft(eventID: event.id, score: 8, note: "", visibility: .friends) }
private let oneAdd = LogPhotoChanges(added: [Data([1])])

@MainActor
private struct Rig {
    let vm: EventDetailViewModel
    let reader = StubUserWristbandReader()
    let writer = StubWristbandWriter()
    let rows = StubPhotoRows()
    let storage = RecordingPhotoStorage()
    let rowWriter = RecordingPhotoRowWriter()
    let queue = QueueStub()

    init(existing: Bool = true) {
        reader.stubbedResult = existing ? ExistingWristband(score: 8, note: nil, visibility: "friends", serial: 3, id: wristbandID) : nil
        let sync = WristbandPhotoSync(storage: storage, rows: rows, rowWriter: rowWriter)
        vm = EventDetailViewModel(
            event: event, scoreReader: ScoreStub(), friendsReader: FriendsStub(), savedEventsClient: SavedStub(),
            userWristbandReader: reader, wristbandWriter: writer, photoRows: rows, photoSync: sync,
            currentUserIDProvider: { ownerID }
        )
        vm.pendingWritesStore = queue
    }
}

@MainActor
@Suite("EventDetailViewModel photos")
struct EventDetailViewModelPhotoTests {

    @Test("load wires wristbandID and photos into the prefill")
    func prefill() async {
        let rig = Rig()
        let photo = WristbandPhoto(id: UUID(), wristbandID: wristbandID, path: "p", position: 0)
        rig.rows.result = .success([photo])
        await rig.vm.load()
        #expect(rig.vm.prefill?.wristbandID == wristbandID)
        #expect(rig.vm.prefill?.photos == [photo])
    }

    @Test("a photo read failure makes photos nil without failing the lookup")
    func prefillPhotosFail() async {
        let rig = Rig()
        rig.rows.result = .failure(PhotoTestError())
        await rig.vm.load()
        #expect(rig.vm.prefill != nil)
        #expect(rig.vm.prefill?.photos == nil)
        #expect(!rig.vm.prefillLookupFailed)
    }

    @Test("posted with a prefill uses its wristband id and uploads")
    func postedWithPrefill() async {
        let rig = Rig()
        await rig.vm.load()
        let reads = rig.reader.queriedEventIDs.count
        await rig.vm.collect(draft(), photos: oneAdd)?.value
        #expect(rig.storage.log == ["upload:0"])
        #expect(rig.vm.photoNotice == nil)
        #expect(rig.vm.lastOutcome == .posted)
        // Only the post-sync prefill refresh reads the wristband; the id came from the prefill.
        #expect(rig.reader.queriedEventIDs.count == reads + 1)
    }

    @Test("posted without a prefill resolves the id after the save")
    func postedWithoutPrefill() async {
        let rig = Rig()
        await rig.vm.collect(draft(), photos: oneAdd)?.value
        #expect(rig.storage.log == ["upload:0"])
    }

    @Test("posted where the wristband can't be found tells the user and makes no calls")
    func postedNoWristband() async {
        let rig = Rig(existing: false)
        await rig.vm.collect(draft(), photos: oneAdd)?.value
        #expect(rig.storage.log.isEmpty)
        #expect(rig.vm.photoNotice == "1 photo didn't attach. Add it again from the show.")
        #expect(rig.vm.lastOutcome == .posted)
    }

    @Test("a partial failure is already noticed when the outcome lands")
    func partialFailure() async {
        let rig = Rig()
        rig.rowWriter.insertFails = true
        await rig.vm.collect(draft(), photos: oneAdd)?.value
        #expect(rig.vm.photoNotice == "1 photo didn't attach. Add it again from the show.")
        #expect(rig.vm.lastOutcome == .posted)
    }

    @Test("queued with photos queues the draft only and sets the notice")
    func queued() async {
        let rig = Rig()
        rig.writer.stubbedError = OfflineError()
        await rig.vm.collect(draft(), photos: oneAdd)?.value
        #expect(rig.queue.count == 1)
        #expect(rig.storage.log.isEmpty && rig.rowWriter.log.isEmpty)
        #expect(rig.vm.photoNotice == LogPhotoNotice.queued(oneAdd))
        #expect(rig.vm.lastOutcome == .queued)
    }

    @Test("no photo changes means no photo calls and no notice")
    func noChanges() async {
        let rig = Rig()
        await rig.vm.collect(draft())?.value
        #expect(rig.storage.log.isEmpty && rig.rowWriter.log.isEmpty)
        #expect(rig.vm.photoNotice == nil)
    }

    @Test("clearRevealState clears the notice")
    func clears() async {
        let rig = Rig(existing: false)
        await rig.vm.collect(draft(), photos: oneAdd)?.value
        rig.vm.clearRevealState()
        #expect(rig.vm.photoNotice == nil)
    }
}
