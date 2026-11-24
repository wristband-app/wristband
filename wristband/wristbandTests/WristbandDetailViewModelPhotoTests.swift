//
//  WristbandDetailViewModelPhotoTests.swift
//  wristbandTests
//
//  DF-2c: wristband detail Edit saves photo changes after the row posts, and reload refetches photos.
//

import Testing
import Foundation
@testable import wristband

private struct PhotoDetailError: Error {}

private struct PhotoDetailScoreReader: EventScoreReader {
    func score(for eventID: UUID) async throws -> EventScore { EventScore(avg: 8, count: 5, buckets: []) }
}

private struct PhotoDetailFriendsReader: FriendsEventWristbandsReader {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] { [] }
}

private final class PhotoDetailPendingStore: PendingWristbandWriting, @unchecked Sendable {
    private(set) var enqueued: [LogDraft] = []
    func enqueue(_ draft: LogDraft, for userID: UUID) throws { enqueued.append(draft) }
    func hasPendingWrite(for eventID: UUID) -> Bool { false }
}

@MainActor
private struct PhotoRig {
    let vm: WristbandDetailViewModel
    let writer = StubWristbandWriter()
    let reader = StubUserWristbandReader()
    let rows = StubPhotoRows()
    let storage = RecordingPhotoStorage()
    let rowWriter = RecordingPhotoRowWriter()
    let store = PhotoDetailPendingStore()
    let item: ProfileWristband

    init(userID: UUID? = UUID(), writerError: Error? = nil) {
        let collection = ProfileFixtures.wristbands()
        item = collection[0]
        writer.stubbedError = writerError
        vm = WristbandDetailViewModel(
            item: item, collection: collection,
            scoreReader: PhotoDetailScoreReader(), friendsReader: PhotoDetailFriendsReader(),
            userWristbandReader: reader, photoRows: rows,
            photoSync: WristbandPhotoSync(storage: storage, rows: rows, rowWriter: rowWriter),
            writer: writer, currentUserIDProvider: { userID }
        )
        vm.pendingWritesStore = store
    }

    func draft() -> LogDraft {
        LogDraft(eventID: item.event.id, score: 6, note: "n", visibility: .everyone)
    }

    func photo(_ position: Int) -> WristbandPhoto {
        WristbandPhoto(id: UUID(), wristbandID: item.id, path: "p\(position)", position: position)
    }

    func settle() async { await vm.saveTask?.value }
}

@MainActor
@Suite("WristbandDetailViewModel photos (DF-2c)")
struct WristbandDetailViewModelPhotoTests {

    @Test("save posted applies the photo changes after the row write and refreshes photosState")
    func savePosted() async throws {
        let rig = PhotoRig()
        rig.rows.result = .success([rig.photo(0)])
        rig.vm.save(rig.draft(), photos: LogPhotoChanges(added: [Data([1])]))
        await rig.settle()
        #expect(rig.writer.calls.count == 1)
        #expect(rig.storage.log == ["upload:1"])
        #expect(rig.rowWriter.log == ["insert:1"])
        #expect(rig.vm.toast == nil)
        guard case .loaded(let photos) = rig.vm.photosState else {
            Issue.record("expected loaded photos"); return
        }
        #expect(photos.count == 1)
    }

    @Test("save with no photo changes does not touch storage or rows")
    func saveWithoutPhotos() async {
        let rig = PhotoRig()
        rig.vm.save(rig.draft())
        await rig.settle()
        #expect(rig.storage.log.isEmpty)
        #expect(rig.rowWriter.log.isEmpty)
    }

    @Test("save queued offline skips photo sync and toasts the queued notice as an error")
    func saveQueued() async {
        let rig = PhotoRig(writerError: PhotoDetailError())
        let changes = LogPhotoChanges(added: [Data([1])])
        rig.vm.save(rig.draft(), photos: changes)
        await rig.settle()
        #expect(rig.store.enqueued.count == 1)
        #expect(rig.storage.log.isEmpty)
        #expect(rig.rowWriter.log.isEmpty)
        #expect(rig.vm.toast?.variant == .error)
        let notice = LogPhotoNotice.queued(changes) ?? "missing"
        #expect(rig.vm.toast?.message == "Saved offline. \(notice)")
    }

    @Test("save queued without photo changes keeps the plain success toast")
    func saveQueuedNoPhotos() async {
        let rig = PhotoRig(writerError: PhotoDetailError())
        rig.vm.save(rig.draft())
        await rig.settle()
        #expect(rig.vm.toast?.variant == .success)
    }

    @Test("partial photo failure keeps the saved wristband and toasts how many failed")
    func partialFailure() async {
        let rig = PhotoRig()
        rig.storage.failUploadAtIndexes = [1]
        rig.vm.save(rig.draft(), photos: LogPhotoChanges(added: [Data([1]), Data([2])]))
        await rig.settle()
        #expect(rig.vm.item.score == 6)
        #expect(rig.storage.log == ["upload:0"])
        #expect(rig.rowWriter.log == ["insert:0"])
        #expect(rig.vm.toast?.variant == .error)
        #expect(rig.vm.toast?.message == LogPhotoNotice.posted(PhotoSyncResult(failedAdds: 1)))
    }

    @Test("a signed-out save with photo changes reports them as failed")
    func noUserPhotosFail() async {
        let rig = PhotoRig(userID: nil)
        rig.vm.save(rig.draft(), photos: LogPhotoChanges(added: [Data([1])]))
        await rig.settle()
        #expect(rig.storage.log.isEmpty)
        #expect(rig.vm.toast?.message == LogPhotoNotice.posted(PhotoSyncResult(failedAdds: 1)))
    }

    @Test("reloadOwnWristband refetches photos")
    func reloadRefetchesPhotos() async {
        let rig = PhotoRig()
        await rig.vm.load()
        if case .loaded(let before) = rig.vm.photosState { #expect(before.isEmpty) } else { Issue.record("expected loaded") }
        rig.rows.result = .success([rig.photo(0), rig.photo(1)])
        rig.reader.stubbedResult = ExistingWristband(
            score: rig.item.score, note: rig.item.note, visibility: rig.item.visibility.rawValue, serial: rig.item.serial
        )
        await rig.vm.reloadOwnWristband()
        if case .loaded(let after) = rig.vm.photosState { #expect(after.count == 2) } else { Issue.record("expected loaded") }
    }

    @Test("prefill carries loaded photos and the wristband id")
    func prefillCarriesPhotos() async {
        let rig = PhotoRig()
        rig.rows.result = .success([rig.photo(0)])
        await rig.vm.load()
        #expect(rig.vm.prefill.wristbandID == rig.item.id)
        #expect(rig.vm.prefill.photos?.count == 1)
    }
}
