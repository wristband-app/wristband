//
//  FriendsStoreTests.swift
//  wristbandTests
//

import Foundation
import Testing
@testable import wristband

private struct StubError: Error {}

private final class StubFollowsClient: FollowsReader, FollowWriter, @unchecked Sendable {
    var graph: Result<FollowGraph, Error> = .success(FollowGraph(following: [], followers: []))
    var writeError: Error?
    private(set) var calls: [(UUID, Bool)] = []
    private(set) var graphCalls = 0
    var gatesWrites = false
    var gatesReads = false
    private var writeGate: CheckedContinuation<Void, Never>?
    private var readGate: CheckedContinuation<Void, Never>?

    func myFollowGraph() async throws -> FollowGraph {
        graphCalls += 1
        if gatesReads { await withCheckedContinuation { readGate = $0 } }
        return try graph.get()
    }

    func setFollowing(_ userID: UUID, _ following: Bool) async throws {
        calls.append((userID, following))
        if gatesWrites { await withCheckedContinuation { writeGate = $0 } }
        if let writeError { throw writeError }
    }

    func releaseWrite() { writeGate?.resume(); writeGate = nil }
    func releaseRead() { readGate?.resume(); readGate = nil }
}

@MainActor @Suite("FriendsStore")
struct FriendsStoreTests {

    let me = UUID()
    let x = UUID()
    let y = UUID()

    private func makeStore(_ stub: StubFollowsClient) -> FriendsStore {
        FriendsStore(reader: stub, writer: stub, currentUserID: { [me] in me })
    }

    private func loaded(_ following: Set<UUID> = [], _ followers: Set<UUID> = [])
        async -> (FriendsStore, StubFollowsClient) {
        let stub = StubFollowsClient()
        stub.graph = .success(FollowGraph(following: following, followers: followers))
        let store = makeStore(stub)
        await store.loadIfNeeded()
        return (store, stub)
    }

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { await Task.yield() }
    }

    @Test func followStateMapping() {
        #expect(FollowState.follow.title == "Follow")
        #expect(FollowState.following.title == "Following")
        #expect(FollowState.followBack.title == "Follow back")
        #expect(FollowState.follow.tint == .ink)
        #expect(FollowState.following.tint == .fill)
        #expect(FollowState.followBack.tint == .ink)
    }

    @Test func stateDerivation() async {
        let (store, _) = await loaded([x, y], [y, me])
        #expect(store.state(for: x) == .following)
        #expect(store.state(for: y) == .following)
        let (other, _) = await loaded([], [x])
        #expect(other.state(for: x) == .followBack)
        #expect(other.state(for: y) == .follow)
    }

    @Test func optimisticFollow() async {
        let (store, stub) = await loaded()
        stub.gatesWrites = true
        let task = Task { await store.toggle(x) }
        await waitUntil { stub.calls.count == 1 }
        #expect(store.state(for: x) == .following)
        stub.releaseWrite()
        await task.value
        #expect(store.state(for: x) == .following)
        #expect(store.toast == nil)
        #expect(store.inFlightIDs.isEmpty)
    }

    @Test func optimisticUnfollow() async {
        let (store, stub) = await loaded([x])
        stub.gatesWrites = true
        let task = Task { await store.toggle(x) }
        await waitUntil { stub.calls.count == 1 }
        #expect(store.state(for: x) == .follow)
        stub.releaseWrite()
        await task.value
        #expect(store.state(for: x) == .follow)
    }

    @Test func rollbackOnFollowFailure() async {
        let (store, stub) = await loaded()
        stub.writeError = StubError()
        await store.toggle(x)
        #expect(store.state(for: x) == .follow)
        #expect(store.toast?.message == "Couldn't follow. Try again.")
        #expect(store.toast?.variant == .error)
    }

    @Test func rollbackOnUnfollowFailure() async {
        let (store, stub) = await loaded([x])
        stub.writeError = StubError()
        await store.toggle(x)
        #expect(store.state(for: x) == .following)
        #expect(store.toast?.message == "Couldn't unfollow. Try again.")
    }

    @Test func followBackFlow() async {
        let (store, stub) = await loaded([], [x])
        #expect(store.state(for: x) == .followBack)
        await store.toggle(x)
        #expect(store.state(for: x) == .following)
        #expect(stub.calls.map(\.1) == [true])
        await store.toggle(x)
        #expect(store.state(for: x) == .followBack)
    }

    @Test func rollbackPreservesFollowBack() async {
        let (store, stub) = await loaded([], [x])
        stub.writeError = StubError()
        await store.toggle(x)
        #expect(store.state(for: x) == .followBack)
    }

    @Test func doubleTapMakesOneCall() async {
        let (store, stub) = await loaded()
        stub.gatesWrites = true
        let first = Task { await store.toggle(x) }
        await waitUntil { stub.calls.count == 1 }
        await store.toggle(x)
        #expect(stub.calls.count == 1)
        stub.releaseWrite()
        await first.value
        #expect(store.state(for: x) == .following)
    }

    @Test func independentUsers() async {
        let (store, stub) = await loaded()
        stub.gatesWrites = true
        let first = Task { await store.toggle(x) }
        await waitUntil { stub.calls.count == 1 }
        stub.gatesWrites = false
        await store.toggle(y)
        #expect(stub.calls.count == 2)
        stub.releaseWrite()
        await first.value
        #expect(store.state(for: x) == .following)
        #expect(store.state(for: y) == .following)
    }

    @Test func retapAfterCompletion() async {
        let (store, stub) = await loaded()
        await store.toggle(x)
        await store.toggle(x)
        #expect(stub.calls.count == 2)
        #expect(store.state(for: x) == .follow)
    }

    @Test func loadOverlappingCompletedToggle() async {
        let stub = StubFollowsClient()
        stub.gatesReads = true
        let store = makeStore(stub)
        let load = Task { await store.loadIfNeeded() }
        await waitUntil { stub.graphCalls == 1 }
        await store.toggle(x)
        stub.releaseRead()
        await load.value
        #expect(store.state(for: x) == .following)
    }

    @Test func loadOverlappingInFlightToggle() async {
        let (store, stub) = await loaded([x])
        stub.gatesWrites = true
        stub.graph = .success(FollowGraph(following: [x], followers: []))
        let toggle = Task { await store.toggle(x) }
        await waitUntil { stub.calls.count == 1 }
        await store.reload()
        #expect(store.state(for: x) == .follow)
        stub.releaseWrite()
        await toggle.value
    }

    @Test func failedToggleDuringLoadLetsServerValueWin() async {
        let stub = StubFollowsClient()
        stub.gatesReads = true
        stub.graph = .success(FollowGraph(following: [x], followers: []))
        stub.writeError = StubError()
        let store = makeStore(stub)
        let load = Task { await store.loadIfNeeded() }
        await waitUntil { stub.graphCalls == 1 }
        await store.toggle(x) // fails and rolls back while the load is running
        stub.releaseRead()
        await load.value
        #expect(store.state(for: x) == .following)
    }

    @Test func currentUserIDIsReadOnce() {
        final class Reads: @unchecked Sendable { var count = 0 }
        let reads = Reads()
        let id = UUID()
        let store = FriendsStore(reader: StubFollowsClient(), writer: StubFollowsClient(), currentUserID: { reads.count += 1; return id })
        #expect(store.currentUserID == id)
        #expect(store.currentUserID == id)
        #expect(reads.count == 1)
    }

    @Test func selfToggleIsNoOp() async {
        let (store, stub) = await loaded()
        await store.toggle(me)
        #expect(stub.calls.isEmpty)
        #expect(store.following.isEmpty)
    }

    @Test func loadIfNeededLoadsOnceAndRetriesAfterFailure() async {
        let stub = StubFollowsClient()
        let store = makeStore(stub)
        await store.loadIfNeeded()
        await store.loadIfNeeded()
        #expect(stub.graphCalls == 1)

        let failing = StubFollowsClient()
        failing.graph = .failure(StubError())
        let failingStore = makeStore(failing)
        await failingStore.loadIfNeeded()
        #expect(failingStore.loadState == .failed)
        #expect(failingStore.toast == nil)
        await failingStore.loadIfNeeded()
        #expect(failing.graphCalls == 2)
    }

    @Test func toggleWorksAfterLoadFailure() async {
        let stub = StubFollowsClient()
        stub.graph = .failure(StubError())
        let store = makeStore(stub)
        await store.loadIfNeeded()
        await store.toggle(x)
        #expect(store.state(for: x) == .following)
    }

    @Test func reloadAfterFailureKeepsPriorSets() async {
        let (store, stub) = await loaded([x], [y])
        stub.graph = .failure(StubError())
        await store.reload()
        #expect(store.loadState == .failed)
        #expect(store.following == [x])
        #expect(store.followers == [y])
        #expect(store.toast == nil)
    }

    @Test func toggleNeverMutatesFollowers() async {
        let (store, stub) = await loaded([], [x])
        await store.toggle(x)
        stub.writeError = StubError()
        await store.toggle(x)
        #expect(store.followers == [x])
    }

    @Test func reloadReplacesFollowersFromServer() async {
        let (store, stub) = await loaded([], [x])
        stub.graph = .success(FollowGraph(following: [], followers: [y]))
        await store.reload()
        #expect(store.state(for: x) == .follow)
        #expect(store.state(for: y) == .followBack)
    }
}
