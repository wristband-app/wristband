//
//  PhotoCleanupWristbandDeleterTests.swift
//  wristbandTests
//
//  DF-2b: the wristband delete runs first; photo removal is best effort.
//

import Testing
import Foundation
@testable import wristband

actor PhotoCallLog {
    private(set) var calls: [String] = []
    func record(_ call: String) { calls.append(call) }
}

struct StubPhotoStore: WristbandPhotoStoring {
    let log: PhotoCallLog
    var removeFails = false
    func upload(_ jpeg: Data, ownerID: UUID, wristbandID: UUID, index: Int) async throws -> String { "" }
    func download(path: String) async throws -> Data { Data() }
    func remove(paths: [String]) async throws {}
    func removeAll(ownerID: UUID, wristbandID: UUID) async throws {
        await log.record("removeWristband")
        if removeFails { throw WristbandPhotoError.cleanupStalled }
    }
    func removeAll(ownerID: UUID) async throws {
        await log.record("removeAccount")
        if removeFails { throw WristbandPhotoError.cleanupStalled }
    }
}

private struct StubDeleter: WristbandDeleter {
    let log: PhotoCallLog
    var fails = false
    func delete(wristbandID: UUID) async throws {
        await log.record("delete")
        if fails { throw WristbandPhotoError.notConfigured }
    }
}

@Suite("PhotoCleanupWristbandDeleter")
struct PhotoCleanupWristbandDeleterTests {

    @Test("deletes the wristband, then removes its photos")
    func order() async throws {
        let log = PhotoCallLog()
        let deleter = PhotoCleanupWristbandDeleter(inner: StubDeleter(log: log), photos: StubPhotoStore(log: log), currentUserID: { UUID() })
        try await deleter.delete(wristbandID: UUID())
        #expect(await log.calls == ["delete", "removeWristband"])
    }

    @Test("a photo removal failure is swallowed")
    func removalFails() async throws {
        let log = PhotoCallLog()
        let deleter = PhotoCleanupWristbandDeleter(inner: StubDeleter(log: log), photos: StubPhotoStore(log: log, removeFails: true), currentUserID: { UUID() })
        try await deleter.delete(wristbandID: UUID())
        #expect(await log.calls == ["delete", "removeWristband"])
    }

    @Test("a failed delete rethrows and removes nothing")
    func deleteFails() async {
        let log = PhotoCallLog()
        let deleter = PhotoCleanupWristbandDeleter(inner: StubDeleter(log: log, fails: true), photos: StubPhotoStore(log: log), currentUserID: { UUID() })
        await #expect(throws: WristbandPhotoError.self) { try await deleter.delete(wristbandID: UUID()) }
        #expect(await log.calls == ["delete"])
    }
}
