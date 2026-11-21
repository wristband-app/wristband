//
//  AppleReauthAccountDeleterTests.swift
//  wristbandTests
//
//  F10-05b: Apple re-auth runs first, cancel deletes nothing, and the code only reaches
//  the inner chain when the re-authed Apple user matches the account.
//

import Testing
import Synchronization
import Foundation
import Supabase
@testable import wristband

private actor CallLog {
    private(set) var calls: [String] = []
    func record(_ call: String) { calls.append(call) }
}

private struct LoggingAvatars: AvatarStoring {
    let log: CallLog
    func upload(_ jpeg: Data, for userID: UUID) async throws -> String { "" }
    func removeAll(for userID: UUID, keeping: String?) async throws { await log.record("removeAll") }
}

private struct LoggingDeleter: AccountDeleter {
    let log: CallLog
    var fails = false
    func deleteMyAccount() async throws {
        await log.record("deleteMyAccount")
        if fails { throw AccountDeleterError.notConfigured }
    }
}

/// Synchronous so `makeInner` records before `deleteMyAccount()` returns (no sleep in tests).
private nonisolated final class CodeLog: Sendable {
    private let box = Mutex<[String?]>([])
    func record(_ code: String?) { box.withLock { $0.append(code) } }
    var codes: [String?] { box.withLock { $0 } }
}

@Suite("AppleReauthAccountDeleter")
struct AppleReauthAccountDeleterTests {

    private typealias SignInError = AppleSignInSupport.SignInError

    private func makeDeleter(
        log: CallLog,
        codes: CodeLog = CodeLog(),
        appleUserID: String? = "apple-user",
        result: Result<AppleReauthorization, Error>,
        innerFails: Bool = false,
        withAvatars: Bool = false
    ) -> AppleReauthAccountDeleter {
        AppleReauthAccountDeleter(
            appleUserID: { appleUserID },
            reauthorize: {
                await log.record("reauthorize")
                return try result.get()
            },
            makeInner: { code in
                codes.record(code)
                let leaf = LoggingDeleter(log: log, fails: innerFails)
                guard withAvatars else { return leaf }
                return AvatarCleanupAccountDeleter(avatars: LoggingAvatars(log: log), currentUserID: { UUID() }, inner: leaf)
            }
        )
    }

    private let match = AppleReauthorization(authorizationCode: "code-123", user: "apple-user")

    @Test("non-Apple account skips the prompt and deletes without a code")
    func nonApple() async throws {
        let log = CallLog()
        let deleter = makeDeleter(log: log, appleUserID: nil, result: .success(match))
        #expect(try await deleter.authorizationCode() == nil)
        try await deleter.deleteMyAccount()
        #expect(await log.calls == ["deleteMyAccount"])
    }

    @Test("matching user passes the code on")
    func matching() async throws {
        let deleter = makeDeleter(log: CallLog(), result: .success(match))
        #expect(try await deleter.authorizationCode() == "code-123")
    }

    @Test("mismatched user deletes without a code")
    func mismatch() async throws {
        let log = CallLog()
        let deleter = makeDeleter(log: log, result: .success(.init(authorizationCode: "code-123", user: "someone-else")))
        #expect(try await deleter.authorizationCode() == nil)
        #expect(await log.calls == ["reauthorize"])
        try await deleter.deleteMyAccount()
        #expect(await log.calls == ["reauthorize", "reauthorize", "deleteMyAccount"])
    }

    @Test("a non-cancel re-auth error deletes without a code")
    func otherError() async throws {
        let log = CallLog()
        let deleter = makeDeleter(log: log, result: .failure(SignInError.authorization(AccountDeleterError.notConfigured)))
        #expect(try await deleter.authorizationCode() == nil)
        #expect(await log.calls == ["reauthorize"])
        try await deleter.deleteMyAccount()
        #expect(await log.calls == ["reauthorize", "reauthorize", "deleteMyAccount"])
    }

    @Test("cancel throws canceled and deletes nothing")
    func cancel() async {
        let log = CallLog()
        let deleter = makeDeleter(log: log, result: .failure(SignInError.canceled), withAvatars: true)
        await #expect(throws: AccountDeleterError.canceled) { try await deleter.deleteMyAccount() }
        #expect(await log.calls == ["reauthorize"])
    }

    @Test("order with avatar cleanup: re-auth, avatars, account")
    func order() async throws {
        let log = CallLog()
        let deleter = makeDeleter(log: log, result: .success(match), withAvatars: true)
        try await deleter.deleteMyAccount()
        #expect(await log.calls == ["reauthorize", "removeAll", "deleteMyAccount"])
    }

    @Test("inner failure is rethrown")
    func innerFails() async {
        let deleter = makeDeleter(log: CallLog(), result: .success(match), innerFails: true)
        await #expect(throws: AccountDeleterError.notConfigured) { try await deleter.deleteMyAccount() }
    }

    @Test("the inner factory receives the code")
    func factoryGetsCode() async throws {
        let codes = CodeLog()
        let deleter = makeDeleter(log: CallLog(), codes: codes, result: .success(match))
        try await deleter.deleteMyAccount()
        #expect(codes.codes == ["code-123"])
    }

    @Test("request body encoding omits a nil code")
    func encoding() throws {
        let encoder = JSONEncoder()
        let withCode = try encoder.encode(DeleteAccountRequest(appleAuthorizationCode: "x"))
        let withoutCode = try encoder.encode(DeleteAccountRequest(appleAuthorizationCode: nil))
        #expect(String(data: withCode, encoding: .utf8) == #"{"appleAuthorizationCode":"x"}"#)
        #expect(String(data: withoutCode, encoding: .utf8) == "{}")
    }

    @Test("no user gives no Apple id")
    func noUser() {
        #expect(AppleReauthAccountDeleter.appleUserID(from: nil) == nil)
    }

    private func user(identities: [UserIdentity]?) -> User {
        User(id: UUID(), appMetadata: [:], userMetadata: [:], aud: "authenticated",
             createdAt: Date(), updatedAt: Date(), identities: identities)
    }

    private func identity(_ provider: String, id: String) -> UserIdentity {
        UserIdentity(id: id, identityId: UUID(), userId: UUID(), identityData: [:], provider: provider,
                     createdAt: nil, lastSignInAt: nil, updatedAt: nil)
    }

    @Test("picks the Apple identity's provider id, ignoring other providers")
    func appleIdentity() {
        let account = user(identities: [identity("email", id: "email-id"), identity("apple", id: "apple-sub")])
        #expect(AppleReauthAccountDeleter.appleUserID(from: account) == "apple-sub")
    }

    @Test("no Apple identity gives nil")
    func noAppleIdentity() {
        #expect(AppleReauthAccountDeleter.appleUserID(from: user(identities: [identity("email", id: "e")])) == nil)
        #expect(AppleReauthAccountDeleter.appleUserID(from: user(identities: nil)) == nil)
    }
}
