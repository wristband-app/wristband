//
//  WristbandPhotoSyncTests.swift
//  wristbandTests
//
//  DF-2c: photo sync algorithm and the notice copy.
//

import Testing
import Foundation
@testable import wristband

private struct SyncError: Error {}

final class RecordingPhotoStorage: WristbandPhotoStoring, @unchecked Sendable {
    var log: [String] = []
    var failUploadAtIndexes: Set<Int> = []
    func upload(_ jpeg: Data, ownerID: UUID, wristbandID: UUID, index: Int) async throws -> String {
        if failUploadAtIndexes.contains(index) { throw SyncError() }
        log.append("upload:\(index)")
        return "uploaded-\(index)"
    }
    func download(path: String) async throws -> Data { Data() }
    func remove(paths: [String]) async throws { log.append("remove:\(paths.joined(separator: ","))") }
    func removeAll(ownerID: UUID, wristbandID: UUID) async throws {}
    func removeAll(ownerID: UUID) async throws {}
}

final class RecordingPhotoRowWriter: WristbandPhotoRowWriting, @unchecked Sendable {
    var log: [String] = []
    var deleteFails = false
    var insertFails = false
    func insert(wristbandID: UUID, ownerID: UUID, path: String, position: Int) async throws {
        if insertFails { throw SyncError() }
        log.append("insert:\(position)")
    }
    func delete(photoIDs: [UUID]) async throws {
        if deleteFails { throw SyncError() }
        log.append("delete:\(photoIDs.count)")
    }
}

private func photo(_ position: Int) -> WristbandPhoto {
    WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "path\(position)", position: position)
}

@MainActor
@Suite("WristbandPhotoSync")
struct WristbandPhotoSyncTests {

    private let storage = RecordingPhotoStorage()
    private let rows = StubPhotoRows()
    private let writer = RecordingPhotoRowWriter()

    private func apply(_ changes: LogPhotoChanges) async -> PhotoSyncResult {
        await WristbandPhotoSync(storage: storage, rows: rows, rowWriter: writer)
            .apply(changes, wristbandID: UUID(), ownerID: UUID())
    }

    @Test("removals delete rows, then objects")
    func removals() async {
        let result = await apply(LogPhotoChanges(removed: [photo(0), photo(1)]))
        #expect(result == PhotoSyncResult())
        #expect(writer.log == ["delete:2"])
        #expect(storage.log == ["remove:path0,path1"])
    }

    @Test("a row delete failure skips object removal")
    func deleteFails() async {
        writer.deleteFails = true
        let result = await apply(LogPhotoChanges(removed: [photo(0)]))
        #expect(result.failedRemovals == 1)
        #expect(storage.log.isEmpty)
    }

    @Test("adds fill free positions and upload index equals position")
    func freePositions() async {
        rows.result = .success([photo(0), photo(2)])
        let result = await apply(LogPhotoChanges(added: [Data([1]), Data([2])]))
        #expect(result == PhotoSyncResult())
        #expect(storage.log == ["upload:1", "upload:3"])
        #expect(writer.log == ["insert:1", "insert:3"])
    }

    @Test("adds beyond the free slots count as failed")
    func excess() async {
        rows.result = .success([photo(0), photo(1), photo(2)])
        let result = await apply(LogPhotoChanges(added: [Data([1]), Data([2]), Data([3])]))
        #expect(result.failedAdds == 2)
        #expect(storage.log == ["upload:3"])
    }

    @Test("an upload failure skips the insert and the rest continue")
    func uploadFails() async {
        storage.failUploadAtIndexes = [0]
        let result = await apply(LogPhotoChanges(added: [Data([1]), Data([2])]))
        #expect(result.failedAdds == 1)
        #expect(writer.log == ["insert:1"])
    }

    @Test("an insert failure removes the uploaded object")
    func insertFails() async {
        writer.insertFails = true
        let result = await apply(LogPhotoChanges(added: [Data([1])]))
        #expect(result.failedAdds == 1)
        #expect(storage.log == ["upload:0", "remove:uploaded-0"])
    }

    @Test("a rows re-read failure fails every add without uploading")
    func rereadFails() async {
        rows.result = .failure(SyncError())
        let result = await apply(LogPhotoChanges(added: [Data([1]), Data([2])]))
        #expect(result.failedAdds == 2)
        #expect(storage.log.isEmpty)
    }

    @Test("empty changes make no calls")
    func empty() async {
        _ = await apply(.none)
        #expect(storage.log.isEmpty && writer.log.isEmpty)
    }
}

@Suite("LogPhotoNotice")
struct LogPhotoNoticeTests {

    @Test("queued copy")
    func queued() {
        #expect(LogPhotoNotice.queued(.none) == nil)
        #expect(LogPhotoNotice.queued(LogPhotoChanges(added: [Data()])) == "Your photos didn't attach. Add them again once you're back online.")
        #expect(LogPhotoNotice.queued(LogPhotoChanges(removed: [photo(0)])) == "Your photo changes didn't save. Try again once you're back online.")
    }

    @Test("posted copy")
    func posted() {
        #expect(LogPhotoNotice.posted(PhotoSyncResult()) == nil)
        #expect(LogPhotoNotice.posted(PhotoSyncResult(failedAdds: 1)) == "1 photo didn't attach. Add it again from the show.")
        #expect(LogPhotoNotice.posted(PhotoSyncResult(failedAdds: 3)) == "3 photos didn't attach. Add them again from the show.")
        #expect(LogPhotoNotice.posted(PhotoSyncResult(failedRemovals: 1)) == "A photo you removed is still attached. Try removing it again.")
    }
}
