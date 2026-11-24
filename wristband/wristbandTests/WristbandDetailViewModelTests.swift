//
//  WristbandDetailViewModelTests.swift
//  wristbandTests
//
//  F5-02: load, prefill, optimistic save (success, revert, offline enqueue) and reload.
//

import Testing
import Foundation
@testable import wristband

private struct DetailStubError: Error {}

private final class DetailScoreReader: EventScoreReader, @unchecked Sendable {
    var fails = false
    func score(for eventID: UUID) async throws -> EventScore {
        if fails { throw DetailStubError() }
        return EventScore(avg: 8, count: 5, buckets: [])
    }
}

private final class DetailFriendsReader: FriendsEventWristbandsReader, @unchecked Sendable {
    var fails = false
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] {
        if fails { throw DetailStubError() }
        return [FriendWristbandEntry(ownerID: UUID(), displayName: "Maya", username: "m", avatarURL: nil, score: 9, note: nil)]
    }
}

private final class DetailPendingStore: PendingWristbandWriting, @unchecked Sendable {
    private(set) var enqueued: [LogDraft] = []
    var queuedEventIDs: Set<UUID> = []
    func enqueue(_ draft: LogDraft, for userID: UUID) throws { enqueued.append(draft) }
    func hasPendingWrite(for eventID: UUID) -> Bool { queuedEventIDs.contains(eventID) }
}

@MainActor
private final class UpdateRecorder {
    var updates: [ProfileWristband] = []
}

@MainActor
private struct Rig {
    let vm: WristbandDetailViewModel
    let writer = StubWristbandWriter()
    let reader = StubUserWristbandReader()
    let store = DetailPendingStore()
    let score = DetailScoreReader()
    let friends = DetailFriendsReader()
    let recorder = UpdateRecorder()
    let item: ProfileWristband

    init(userID: UUID? = UUID(), writerError: Error? = nil, writerDelay: Duration = .zero) {
        let collection = ProfileFixtures.wristbands()
        item = collection[0]
        writer.stubbedError = writerError
        writer.sleepDuration = writerDelay
        let recorder = recorder
        vm = WristbandDetailViewModel(
            item: item, collection: collection,
            scoreReader: score, friendsReader: friends, userWristbandReader: reader, photoRows: StubPhotoRows(), writer: writer,
            currentUserIDProvider: { userID }, onUpdate: { recorder.updates.append($0) }
        )
        vm.pendingWritesStore = store
    }

    func draft(score: Int = 6, note: String = "Better than I remembered") -> LogDraft {
        LogDraft(eventID: item.event.id, score: score, note: note, visibility: .everyone)
    }

    func settle() async { await vm.saveTask?.value }
}

@MainActor
@Suite("WristbandDetailViewModel")
struct WristbandDetailViewModelTests {

    @Test("load fills both sections; each fails on its own")
    func load() async {
        let rig = Rig()
        await rig.vm.load()
        if case .loaded = rig.vm.scoreState, case .loaded = rig.vm.friendsState {} else { Issue.record("expected loaded") }

        let failing = Rig()
        failing.score.fails = true
        await failing.vm.load()
        if case .unavailable = failing.vm.scoreState {} else { Issue.record("score should be unavailable") }
        if case .loaded = failing.vm.friendsState {} else { Issue.record("friends should still load") }

        let other = Rig()
        other.friends.fails = true
        await other.vm.load()
        if case .unavailable = other.vm.friendsState {} else { Issue.record("friends should be unavailable") }
        if case .loaded = other.vm.scoreState {} else { Issue.record("score should still load") }
    }

    @Test("prefill mirrors the item")
    func prefill() {
        let rig = Rig()
        #expect(rig.vm.prefill == LogDraftPrefill(
            score: rig.item.score, note: rig.item.note ?? "", visibility: rig.item.visibility, serial: rig.item.serial,
            wristbandID: rig.item.id, photos: nil
        ))
        #expect(rig.vm.rank?.total == 11)
    }

    @Test("save success updates item and rank, calls onUpdate once and writes the draft")
    func saveSuccess() async {
        let rig = Rig()
        rig.vm.save(rig.draft(score: 6))
        await rig.settle()
        #expect(rig.vm.item.score == 6 && rig.vm.item.note == "Better than I remembered")
        #expect(rig.vm.rank?.position != 1)
        #expect(rig.recorder.updates.count == 1)
        #expect(rig.writer.calls.map(\.draft.eventID) == [rig.item.event.id])
        #expect(rig.vm.toast == nil)
        #expect(rig.vm.isSaving == false)
    }

    @Test("notConfigured reverts and shows the sign-in toast")
    func notConfigured() async {
        let rig = Rig(writerError: WristbandWriterError.notConfigured)
        rig.vm.save(rig.draft())
        await rig.settle()
        #expect(rig.vm.item == rig.item)
        #expect(rig.recorder.updates.count == 2 && rig.recorder.updates.last == rig.item)
        #expect(rig.vm.toast?.variant == .error)
    }

    @Test("transient error with a user and store enqueues, keeps the values and toasts success")
    func transientEnqueues() async {
        let rig = Rig(writerError: DetailStubError())
        rig.vm.save(rig.draft())
        await rig.settle()
        #expect(rig.store.enqueued.count == 1)
        #expect(rig.vm.item.score == 6)
        #expect(rig.vm.toast?.variant == .success)
    }

    @Test("transient error without a user reverts")
    func transientNoUser() async {
        let rig = Rig(userID: nil, writerError: DetailStubError())
        rig.vm.save(rig.draft())
        await rig.settle()
        #expect(rig.vm.item == rig.item)
        #expect(rig.store.enqueued.isEmpty)
        #expect(rig.vm.toast?.variant == .error)
    }

    @Test("a second save while one is in flight is ignored")
    func secondSaveIgnored() async {
        let rig = Rig(writerDelay: .milliseconds(100))
        rig.vm.save(rig.draft(score: 6))
        rig.vm.save(rig.draft(score: 3))
        await rig.settle()
        #expect(rig.writer.calls.count == 1)
        #expect(rig.vm.item.score == 6)
    }

    @Test("reloadOwnWristband applies changes, ignores nil and errors")
    func reload() async {
        let rig = Rig()
        rig.reader.stubbedResult = nil
        await rig.vm.reloadOwnWristband()
        #expect(rig.vm.item == rig.item)

        rig.reader.stubbedError = DetailStubError()
        await rig.vm.reloadOwnWristband()
        #expect(rig.vm.item == rig.item)

        rig.reader.stubbedError = nil
        rig.reader.stubbedResult = ExistingWristband(score: 3, note: "Changed", visibility: "everyone", serial: rig.item.serial)
        await rig.vm.reloadOwnWristband()
        #expect(rig.vm.item.score == 3 && rig.vm.item.note == "Changed" && rig.vm.item.visibility == .everyone)
        #expect(rig.recorder.updates.count == 1)
        #expect(rig.writer.calls.isEmpty)
    }

    @Test("reloadOwnWristband is skipped while saving")
    func reloadSkippedWhileSaving() async {
        let rig = Rig(writerDelay: .milliseconds(150))
        rig.vm.save(rig.draft(score: 6))
        rig.reader.stubbedResult = ExistingWristband(score: 1, note: nil, visibility: "friends", serial: nil)
        await rig.vm.reloadOwnWristband()
        #expect(rig.vm.item.score == 6)
        await rig.settle()
    }

    @Test("reloadOwnWristband is skipped while an offline write is queued for the event")
    func reloadSkippedWhileQueued() async {
        let rig = Rig()
        rig.store.queuedEventIDs = [rig.item.event.id]
        rig.reader.stubbedResult = ExistingWristband(score: 1, note: nil, visibility: "friends", serial: nil)
        await rig.vm.reloadOwnWristband()
        #expect(rig.vm.item == rig.item)
    }
}

@MainActor
@Suite("WristbandDetailViewModel reappear (#82)")
struct WristbandDetailReappearTests {
    @Test("a second load keeps loaded sections when the readers now fail")
    func reappearWhileOfflineKeepsContent() async {
        let rig = Rig()
        await rig.vm.load()
        rig.score.fails = true
        rig.friends.fails = true
        await rig.vm.load()
        #expect(rig.vm.scoreState.isLoaded)
        #expect(rig.vm.friendsState.isLoaded)
    }

    @Test("first load failure is unavailable and a later load recovers")
    func failureThenRecovery() async {
        let rig = Rig()
        rig.score.fails = true
        await rig.vm.load()
        #expect(!rig.vm.scoreState.isLoaded)
        rig.score.fails = false
        await rig.vm.load()
        #expect(rig.vm.scoreState.isLoaded)
    }
}
