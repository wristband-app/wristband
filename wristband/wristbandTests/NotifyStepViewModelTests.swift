//
//  NotifyStepViewModelTests.swift
//  wristbandTests
//
//  F9-06: the notify step asks iOS once and always lets onboarding continue.
//

import Foundation
import Testing
@testable import wristband

private final class CountingRequester: NotificationAuthorizationRequesting, @unchecked Sendable {
    enum Failure: Error { case boom }

    private let lock = NSLock()
    private var calls = 0
    private var continuation: CheckedContinuation<Bool, Never>?
    private let result: Result<Bool, Failure>
    private let isGated: Bool

    init(result: Result<Bool, Failure> = .success(true), gated: Bool = false) {
        self.result = result
        self.isGated = gated
    }

    var callCount: Int { lock.withLock { calls } }

    func release() {
        let pending = lock.withLock { () -> CheckedContinuation<Bool, Never>? in
            defer { continuation = nil }
            return continuation
        }
        pending?.resume(returning: true)
    }

    func requestAuthorization() async throws -> Bool {
        if isGated {
            // Count and store together so release() can't land between them and hang the test.
            return await withCheckedContinuation { next in
                lock.withLock { calls += 1; continuation = next }
            }
        }
        lock.withLock { calls += 1 }
        return try result.get()
    }
}

@MainActor
@Suite("NotifyStepViewModel")
struct NotifyStepViewModelTests {

    @Test("allow requests once and continues when granted")
    func granted() async {
        let requester = CountingRequester(result: .success(true))
        let viewModel = NotifyStepViewModel(requester: requester)
        #expect(await viewModel.allow() == true)
        #expect(requester.callCount == 1)
        #expect(viewModel.isRequesting == false)
    }

    @Test("allow requests once and continues when denied")
    func denied() async {
        let requester = CountingRequester(result: .success(false))
        let viewModel = NotifyStepViewModel(requester: requester)
        #expect(await viewModel.allow() == true)
        #expect(requester.callCount == 1)
    }

    @Test("allow requests once and continues when the request throws")
    func throwing() async {
        let requester = CountingRequester(result: .failure(.boom))
        let viewModel = NotifyStepViewModel(requester: requester)
        #expect(await viewModel.allow() == true)
        #expect(requester.callCount == 1)
        #expect(viewModel.isRequesting == false)
    }

    @Test("a second tap while the request is in flight is blocked")
    func doubleTap() async {
        let requester = CountingRequester(gated: true)
        let viewModel = NotifyStepViewModel(requester: requester)
        let first = Task { await viewModel.allow() }
        while requester.callCount == 0 { await Task.yield() }
        #expect(viewModel.isRequesting == true)
        #expect(await viewModel.allow() == false)
        #expect(requester.callCount == 1)
        requester.release()
        #expect(await first.value == true)
        #expect(viewModel.isRequesting == false)
    }

    @Test("Not now never prompts: a view model that is not asked makes no request")
    func notNowNeverPrompts() {
        let requester = CountingRequester()
        let viewModel = NotifyStepViewModel(requester: requester)
        #expect(viewModel.isRequesting == false)
        #expect(requester.callCount == 0)
    }
}
