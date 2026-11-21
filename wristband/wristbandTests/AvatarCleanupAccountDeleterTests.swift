//
//  AvatarCleanupAccountDeleterTests.swift
//  wristbandTests
//
//  F9-02b: avatars are removed before the account, and a failed removal blocks deletion.
//

import Testing
import Foundation
@testable import wristband

private actor CallLog {
    private(set) var calls: [String] = []
    func record(_ call: String) { calls.append(call) }
}

private struct LoggingAvatars: AvatarStoring {
    let log: CallLog
    var fails = false
    func upload(_ jpeg: Data, for userID: UUID) async throws -> String { "" }
    func removeAll(for userID: UUID, keeping: String?) async throws {
        await log.record("removeAll")
        if fails { throw AccountDeleterError.notConfigured }
    }
}

private struct LoggingDeleter: AccountDeleter {
    let log: CallLog
    func deleteMyAccount() async throws { await log.record("deleteMyAccount") }
}

@Suite("AvatarCleanupAccountDeleter")
struct AvatarCleanupAccountDeleterTests {

    @Test("removes avatars, then deletes the account")
    func order() async throws {
        let log = CallLog()
        let deleter = AvatarCleanupAccountDeleter(avatars: LoggingAvatars(log: log), currentUserID: { UUID() }, inner: LoggingDeleter(log: log))
        try await deleter.deleteMyAccount()
        #expect(await log.calls == ["removeAll", "deleteMyAccount"])
    }

    @Test("a failed removal rethrows and never deletes the account")
    func removalFails() async {
        let log = CallLog()
        let deleter = AvatarCleanupAccountDeleter(avatars: LoggingAvatars(log: log, fails: true), currentUserID: { UUID() }, inner: LoggingDeleter(log: log))
        await #expect(throws: AccountDeleterError.self) { try await deleter.deleteMyAccount() }
        #expect(await log.calls == ["removeAll"])
    }

    @Test("no signed-in user throws before any call")
    func noUser() async {
        let log = CallLog()
        let deleter = AvatarCleanupAccountDeleter(avatars: LoggingAvatars(log: log), currentUserID: { nil }, inner: LoggingDeleter(log: log))
        await #expect(throws: AccountDeleterError.self) { try await deleter.deleteMyAccount() }
        #expect(await log.calls.isEmpty)
    }
}
