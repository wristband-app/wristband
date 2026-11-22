//
//  WristbandPhotoCleanupAccountDeleterTests.swift
//  wristbandTests
//
//  DF-2b: photos are removed before the account; a failed removal blocks deletion; the paged
//  folder loop terminates.
//

import Testing
import Foundation
@testable import wristband

private struct LoggingAccountDeleter: AccountDeleter {
    let log: PhotoCallLog
    func deleteMyAccount() async throws { await log.record("deleteMyAccount") }
}

private actor Pages {
    var remaining: [[String]]
    private(set) var removeCalls = 0
    init(_ pages: [[String]]) { remaining = pages }
    func next() -> [String] { remaining.isEmpty ? [] : remaining.removeFirst() }
    func removed(_ count: Int) -> Int { removeCalls += 1; return count }
}

@Suite("WristbandPhotoCleanupAccountDeleter")
struct WristbandPhotoCleanupAccountDeleterTests {

    @Test("removes photos, then deletes the account")
    func order() async throws {
        let log = PhotoCallLog()
        let deleter = WristbandPhotoCleanupAccountDeleter(photos: StubPhotoStore(log: log), currentUserID: { UUID() }, inner: LoggingAccountDeleter(log: log))
        try await deleter.deleteMyAccount()
        #expect(await log.calls == ["removeAccount", "deleteMyAccount"])
    }

    @Test("a failed removal never deletes the account")
    func removalFails() async {
        let log = PhotoCallLog()
        let deleter = WristbandPhotoCleanupAccountDeleter(photos: StubPhotoStore(log: log, removeFails: true), currentUserID: { UUID() }, inner: LoggingAccountDeleter(log: log))
        await #expect(throws: WristbandPhotoError.self) { try await deleter.deleteMyAccount() }
        #expect(await log.calls == ["removeAccount"])
    }

    @Test("no signed-in user throws notConfigured before any call")
    func noUser() async {
        let log = PhotoCallLog()
        let deleter = WristbandPhotoCleanupAccountDeleter(photos: StubPhotoStore(log: log), currentUserID: { nil }, inner: LoggingAccountDeleter(log: log))
        await #expect(throws: AccountDeleterError.notConfigured) { try await deleter.deleteMyAccount() }
        #expect(await log.calls.isEmpty)
    }

    @Test("folder loop pages until the list is empty")
    func pages() async throws {
        let pages = Pages([["a", "b"], ["c"]])
        try await WristbandPhotoFolderCleanup.removeAll(list: { await pages.next() }, remove: { await pages.removed($0.count) })
        #expect(await pages.removeCalls == 2)
    }

    @Test("folder loop throws when a pass removes nothing")
    func noProgress() async {
        let pages = Pages([["a"], ["a"]])
        await #expect(throws: WristbandPhotoError.cleanupStalled) {
            try await WristbandPhotoFolderCleanup.removeAll(list: { await pages.next() }, remove: { _ in 0 })
        }
    }

    @Test("folder loop stops at the pass cap")
    func cap() async {
        let pages = Pages(Array(repeating: ["a"], count: 50))
        await #expect(throws: WristbandPhotoError.cleanupStalled) {
            try await WristbandPhotoFolderCleanup.removeAll(list: { await pages.next() }, remove: { await pages.removed($0.count) })
        }
        #expect(await pages.removeCalls == WristbandPhotoFolderCleanup.passCap)
    }
}
