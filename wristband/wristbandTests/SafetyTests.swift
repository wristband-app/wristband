//
//  SafetyTests.swift
//  wristbandTests
//
//  Launch: report, block / unblock and the Blocked accounts list, with a stub SafetyClient.
//

import Testing
import Foundation
@testable import wristband

final class StubSafetyClient: SafetyClient, @unchecked Sendable {
    var blockError: (any Error)?
    var unblockError: (any Error)?
    var reportError: (any Error)?
    var blocked: Result<[BlockedAccount], any Error> = .success([])
    private(set) var blockedIDs: [UUID] = []
    private(set) var unblockedIDs: [UUID] = []
    private(set) var reports: [(UUID, UUID?, ReportReason, String?)] = []

    func block(_ userID: UUID) async throws {
        if let blockError { throw blockError }
        blockedIDs.append(userID)
    }

    func unblock(_ userID: UUID) async throws {
        if let unblockError { throw unblockError }
        unblockedIDs.append(userID)
    }

    func blockedAccounts() async throws -> [BlockedAccount] {
        try blocked.get()
    }

    func report(_ userID: UUID, wristbandID: UUID?, replyID: UUID?, reason: ReportReason, details: String?) async throws {
        if let reportError { throw reportError }
        reports.append((userID, wristbandID, reason, details))
    }
}

private struct Boom: Error {}

private let maya = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!

private func account(_ name: String, _ id: UUID = UUID()) -> BlockedAccount {
    BlockedAccount(id: id, username: name, displayName: nil, avatarPath: nil, blockedAt: .now)
}

@MainActor
@Suite("Report")
struct ReportViewModelTests {

    @Test("can't send without a reason, or with over-long details")
    func needsReason() {
        let model = ReportViewModel(target: ReportTarget(userID: maya, label: "@maya"), client: StubSafetyClient())
        #expect(!model.canSend)
        model.reason = .spam
        #expect(model.canSend)
        model.details = String(repeating: "x", count: ReportViewModel.detailsLimit + 1)
        #expect(!model.canSend)
    }

    @Test("sends the reason, details and wristband; also blocks when asked")
    func sendsAndBlocks() async {
        let client = StubSafetyClient()
        let wristband = UUID()
        let model = ReportViewModel(target: ReportTarget(userID: maya, label: "@maya", wristbandID: wristband), client: client)
        model.reason = .harassment
        model.details = "said awful things"
        model.alsoBlock = true
        await model.send()
        #expect(model.phase == .sent)
        #expect(model.didBlock)
        #expect(client.reports.count == 1)
        #expect(client.reports.first?.0 == maya)
        #expect(client.reports.first?.1 == wristband)
        #expect(client.reports.first?.2 == .harassment)
        #expect(client.blockedIDs == [maya])
        #expect(!model.canSend) // can't send twice
    }

    @Test("a failed block still counts the report as sent")
    func blockFailureKeepsReport() async {
        let client = StubSafetyClient()
        client.blockError = Boom()
        let model = ReportViewModel(target: ReportTarget(userID: maya, label: "@maya"), client: client)
        model.reason = .spam
        model.alsoBlock = true
        await model.send()
        #expect(model.phase == .sent)
        #expect(!model.didBlock)
    }

    @Test("rate limit and network failures show a message and allow retry")
    func failures() async {
        let client = StubSafetyClient()
        client.reportError = SafetyError.rateLimited
        let model = ReportViewModel(target: ReportTarget(userID: maya, label: "@maya"), client: client)
        model.reason = .spam
        await model.send()
        #expect(model.errorText?.contains("tomorrow") == true)
        client.reportError = Boom()
        await model.send()
        #expect(model.errorText?.contains("couldn't send") == true)
        #expect(model.canSend)
    }
}

@MainActor
@Suite("Blocked accounts")
struct BlockedAccountsViewModelTests {

    @Test("loads, unblocks optimistically and rolls back on failure")
    func unblock() async {
        let client = StubSafetyClient()
        let a = account("spammy"), b = account("nina")
        client.blocked = .success([a, b])
        let model = BlockedAccountsViewModel(client: client)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.accounts.map(\.id) == [a.id, b.id])

        await model.unblock(a)
        #expect(model.accounts.map(\.id) == [b.id])
        #expect(client.unblockedIDs == [a.id])
        #expect(model.toast?.variant == .success)

        client.unblockError = Boom()
        await model.unblock(b)
        #expect(model.accounts.map(\.id) == [b.id])
        #expect(model.toast?.variant == .error)
    }

    @Test("a failed first load shows the error state; retry recovers")
    func failedLoad() async {
        let client = StubSafetyClient()
        client.blocked = .failure(Boom())
        let model = BlockedAccountsViewModel(client: client)
        await model.load()
        #expect(model.state == .failed)
        client.blocked = .success([])
        await model.retry()
        #expect(model.state == .loaded)
        #expect(model.accounts.isEmpty)
    }

    @Test("names: display name, else @username")
    func names() {
        #expect(account("nina").name == "@nina")
        let named = BlockedAccount(id: UUID(), username: "x", displayName: "Totally Real", avatarPath: nil, blockedAt: .now)
        #expect(named.name == "Totally Real")
    }
}

@MainActor
@Suite("Friend profile block")
struct FriendProfileBlockTests {

    @Test("block hides the profile and unblock reloads it")
    func blockAndUnblock() async {
        let reader = StubFriendProfileReader()
        reader.theirs = .success(FriendFixtures.wristbands())
        reader.mine = .success(ProfileFixtures.wristbands())
        let safety = StubSafetyClient()
        let model = FriendProfileViewModel(friend: FriendFixtures.ref, reader: reader, safety: safety)
        await model.load()
        #expect(model.state == .loaded)

        #expect(await model.block())
        #expect(model.isBlocked)
        #expect(model.state == .notFound)
        #expect(model.wristbands.isEmpty)
        #expect(safety.blockedIDs == [FriendFixtures.ref.id])

        await model.unblock()
        #expect(!model.isBlocked)
        #expect(model.state == .loaded)
        #expect(safety.unblockedIDs == [FriendFixtures.ref.id])
    }

    @Test("a failed block leaves the profile and toasts")
    func failedBlock() async {
        let reader = StubFriendProfileReader()
        reader.theirs = .success(FriendFixtures.wristbands())
        reader.mine = .success([])
        let safety = StubSafetyClient()
        safety.blockError = Boom()
        let model = FriendProfileViewModel(friend: FriendFixtures.ref, reader: reader, safety: safety)
        await model.load()
        #expect(await model.block() == false)
        #expect(!model.isBlocked)
        #expect(model.state == .loaded)
        #expect(model.toast?.variant == .error)
    }
}
