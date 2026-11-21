//
//  DeleteAccountViewModelTests.swift
//  wristbandTests
//
//  F10-05a: confirm-match, phases and body copy for the B20 Delete account sheet.
//

import Testing
import Foundation
@testable import wristband

private final class StubAccountDeleter: AccountDeleter, @unchecked Sendable {
    private(set) var callCount = 0
    var error: Error?
    /// When set, deleteMyAccount suspends until `resume()`.
    var suspends = false
    private var continuation: CheckedContinuation<Void, Never>?

    func deleteMyAccount() async throws {
        callCount += 1
        if suspends { await withCheckedContinuation { continuation = $0 } }
        if let error { throw error }
    }

    func resume() { continuation?.resume(); continuation = nil }
}

@MainActor
@Suite("DeleteAccountViewModel")
struct DeleteAccountViewModelTests {

    private func makeViewModel(username: String? = "jordan", deleter: StubAccountDeleter = .init()) -> DeleteAccountViewModel {
        DeleteAccountViewModel(username: username, wristbandCount: 3, deleter: deleter)
    }

    @Test("canDelete matrix", arguments: [
        ("", false), ("jord", false), ("Jordan", false), ("@jordan", false),
        ("jordan", true), ("  jordan \n", true)
    ])
    func canDeleteMatrix(input: String, expected: Bool) {
        let viewModel = makeViewModel()
        viewModel.input = input
        #expect(viewModel.canDelete == expected)
    }

    @Test("canDelete is false without a username")
    func nilUsername() {
        let viewModel = DeleteAccountViewModel(username: nil, wristbandCount: 3, deleter: StubAccountDeleter(), didAttemptLoad: true)
        viewModel.input = ""
        #expect(!viewModel.canDelete)
        #expect(viewModel.errorText == DeleteAccountViewModel.usernameUnavailableMessage)
    }

    @Test("nil username while the reload is running shows no error; after it, the error")
    func loadingThenUnavailable() {
        let viewModel = DeleteAccountViewModel(username: nil, wristbandCount: nil, deleter: StubAccountDeleter(), didAttemptLoad: false)
        #expect(viewModel.errorText == nil)
        viewModel.didAttemptLoad = true
        #expect(viewModel.errorText == DeleteAccountViewModel.usernameUnavailableMessage)
    }

    @Test("controls stay locked after a successful delete")
    func busyAfterDeleted() async {
        let viewModel = makeViewModel()
        viewModel.input = "jordan"
        _ = await viewModel.delete()
        #expect(viewModel.isBusy)
    }

    @Test("delete success calls the deleter once and ends deleted")
    func success() async {
        let deleter = StubAccountDeleter()
        let viewModel = makeViewModel(deleter: deleter)
        viewModel.input = "jordan"
        #expect(await viewModel.delete())
        #expect(deleter.callCount == 1)
        #expect(viewModel.phase == .deleted)
    }

    @Test("delete does nothing when the input does not match")
    func mismatchIgnored() async {
        let deleter = StubAccountDeleter()
        let viewModel = makeViewModel(deleter: deleter)
        viewModel.input = "nope"
        #expect(await viewModel.delete() == false)
        #expect(deleter.callCount == 0)
    }

    @Test("failure sets the error copy, keeps input and allows retry")
    func failure() async {
        let deleter = StubAccountDeleter()
        deleter.error = AccountDeleterError.notConfigured
        let viewModel = makeViewModel(deleter: deleter)
        viewModel.input = "jordan"
        #expect(await viewModel.delete() == false)
        #expect(viewModel.phase == .failed("We couldn't delete your account. Check your connection and try again."))
        #expect(viewModel.input == "jordan")
        #expect(viewModel.canDelete)
    }

    @Test("a second delete while in flight is ignored")
    func reentrant() async {
        let deleter = StubAccountDeleter()
        deleter.suspends = true
        let viewModel = makeViewModel(deleter: deleter)
        viewModel.input = "jordan"
        let first = Task { await viewModel.delete() }
        while viewModel.phase != .deleting { await Task.yield() }
        #expect(!viewModel.canDelete)
        #expect(await viewModel.delete() == false)
        deleter.resume()
        #expect(await first.value)
        #expect(deleter.callCount == 1)
    }

    @Test("body text by wristband count")
    func bodyText() {
        let generic = "Your account and everything in it will be permanently removed. This can't be undone."
        #expect(DeleteAccountViewModel.bodyText(wristbandCount: nil) == generic)
        #expect(DeleteAccountViewModel.bodyText(wristbandCount: 0) == generic)
        #expect(DeleteAccountViewModel.bodyText(wristbandCount: 1) == "Your wristband, rating and note will be permanently removed. This can't be undone.")
        #expect(DeleteAccountViewModel.bodyText(wristbandCount: 24) == "Your 24 wristbands, ratings and notes will be permanently removed. This can't be undone.")
    }

    @Test("a cancelled Apple re-auth returns to idle quietly")
    func cancelReturnsToIdle() async {
        let deleter = StubAccountDeleter()
        deleter.error = AccountDeleterError.canceled
        let viewModel = makeViewModel(deleter: deleter)
        viewModel.input = "jordan"
        #expect(await viewModel.delete() == false)
        #expect(viewModel.phase == .idle)
        #expect(viewModel.errorText == nil)
        #expect(viewModel.input == "jordan")
        #expect(viewModel.canDelete)
    }

    @Test("EdgeFunctionAccountDeleter with a nil client throws notConfigured")
    func nilClient() async {
        await #expect(throws: AccountDeleterError.notConfigured) {
            try await EdgeFunctionAccountDeleter(client: nil, appleAuthorizationCode: nil).deleteMyAccount()
        }
    }
}
