//
//  EventDetailViewModelTests.swift
//  wristbandTests
//
//  Unit tests for EventDetailViewModel (F3-01).
//  Uses in-file stubs for the three protocol seams; no network calls.
//  Mirrors SearchResultsViewModelTests structure: @MainActor suite, Swift Testing.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stubs

private final class StubEventScoreReader: EventScoreReader, @unchecked Sendable {
    var stubbedResult: EventScore = EventScore(avg: 0, count: 0, buckets: Array(repeating: 0, count: 11))
    var stubbedError: Error?
    private(set) var callCount = 0

    func score(for eventID: UUID) async throws -> EventScore {
        callCount += 1
        if let error = stubbedError { throw error }
        return stubbedResult
    }
}

private final class StubFriendsReader: FriendsEventWristbandsReader, @unchecked Sendable {
    var stubbedResult: [FriendWristbandEntry] = []
    var stubbedError: Error?
    private(set) var callCount = 0

    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] {
        callCount += 1
        if let error = stubbedError { throw error }
        return stubbedResult
    }
}

private final class StubSavedEventsClient: SavedEventsClient, @unchecked Sendable {
    var stubbedIsSaved = false
    var stubbedError: Error?
    private(set) var setSavedCalls: [(eventID: UUID, saved: Bool)] = []

    func isSaved(eventID: UUID) async throws -> Bool {
        if let error = stubbedError { throw error }
        return stubbedIsSaved
    }

    func setSaved(eventID: UUID, saved: Bool) async throws {
        if let error = stubbedError { throw error }
        setSavedCalls.append((eventID, saved))
        stubbedIsSaved = saved
    }
}

// MARK: - Helpers

private let sampleEvent = Event(
    id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
    name: "Test Show",
    venueName: "Test Venue",
    venueCity: "Test City",
    startsAt: Date(timeIntervalSince1970: 1_743_811_200),
    year: 2026,
    source: "test",
    sourceId: "vm-test-1"
)

private let sampleScore = EventScore(
    avg: 8.7,
    count: 10,
    buckets: [0, 0, 0, 0, 0, 1, 1, 2, 3, 2, 1]
)

private let sampleFriend = FriendWristbandEntry(
    ownerID: UUID(),
    displayName: "Test Friend",
    username: "testfriend",
    avatarURL: nil,
    score: 9,
    note: "Great show!"
)

@MainActor
private func makeVM(
    scoreReader: StubEventScoreReader = StubEventScoreReader(),
    friendsReader: StubFriendsReader = StubFriendsReader(),
    savedClient: StubSavedEventsClient = StubSavedEventsClient()
) -> EventDetailViewModel {
    EventDetailViewModel(
        event: sampleEvent,
        scoreReader: scoreReader,
        friendsReader: friendsReader,
        savedEventsClient: savedClient
    )
}

// MARK: - Test suite

@MainActor
@Suite("EventDetailViewModel")
struct EventDetailViewModelTests {

    // MARK: - Initial state

    @Test("initial scoreState is .loading")
    func initialScoreStateIsLoading() {
        let vm = makeVM()
        guard case .loading = vm.scoreState else {
            Issue.record("Expected .loading; got \(vm.scoreState)")
            return
        }
    }

    @Test("initial friendsState is .loading")
    func initialFriendsStateIsLoading() {
        let vm = makeVM()
        guard case .loading = vm.friendsState else {
            Issue.record("Expected .loading; got \(vm.friendsState)")
            return
        }
    }

    // MARK: - load() — happy path

    @Test("load() transitions scoreState to .loaded on success")
    func loadSetsScoreLoaded() async {
        let scoreReader = StubEventScoreReader()
        scoreReader.stubbedResult = sampleScore
        let vm = makeVM(scoreReader: scoreReader)

        await vm.load()

        guard case .loaded(let score) = vm.scoreState else {
            Issue.record("Expected .loaded; got \(vm.scoreState)")
            return
        }
        #expect(score.count == sampleScore.count)
        #expect(score.avg == sampleScore.avg)
    }

    @Test("load() transitions friendsState to .loaded on success")
    func loadSetsFriendsLoaded() async {
        let friendsReader = StubFriendsReader()
        friendsReader.stubbedResult = [sampleFriend]
        let vm = makeVM(friendsReader: friendsReader)

        await vm.load()

        guard case .loaded(let friends) = vm.friendsState else {
            Issue.record("Expected .loaded; got \(vm.friendsState)")
            return
        }
        #expect(friends.count == 1)
        #expect(friends[0].displayName == sampleFriend.displayName)
    }

    @Test("load() sets isSaved from savedEventsClient")
    func loadSetsSaved() async {
        let savedClient = StubSavedEventsClient()
        savedClient.stubbedIsSaved = true
        let vm = makeVM(savedClient: savedClient)

        await vm.load()

        #expect(vm.isSaved == true)
    }

    // MARK: - load() — failure paths

    @Test("load() transitions scoreState to .unavailable on failure")
    func loadSetsScoreUnavailableOnFailure() async {
        struct TestError: Error {}
        let scoreReader = StubEventScoreReader()
        scoreReader.stubbedError = TestError()
        let vm = makeVM(scoreReader: scoreReader)

        await vm.load()

        guard case .unavailable = vm.scoreState else {
            Issue.record("Expected .unavailable; got \(vm.scoreState)")
            return
        }
    }

    @Test("load() transitions friendsState to .unavailable on failure")
    func loadSetsFriendsUnavailableOnFailure() async {
        struct TestError: Error {}
        let friendsReader = StubFriendsReader()
        friendsReader.stubbedError = TestError()
        let vm = makeVM(friendsReader: friendsReader)

        await vm.load()

        guard case .unavailable = vm.friendsState else {
            Issue.record("Expected .unavailable; got \(vm.friendsState)")
            return
        }
    }

    @Test("load() defaults isSaved to false when savedClient throws")
    func loadDefaultsToNotSavedOnFailure() async {
        struct TestError: Error {}
        let savedClient = StubSavedEventsClient()
        savedClient.stubbedError = TestError()
        let vm = makeVM(savedClient: savedClient)

        await vm.load()

        #expect(vm.isSaved == false)
    }

    @Test("score failure does not block friends from loading")
    func scoreFailureDoesNotBlockFriends() async {
        struct TestError: Error {}
        let scoreReader = StubEventScoreReader()
        scoreReader.stubbedError = TestError()
        let friendsReader = StubFriendsReader()
        friendsReader.stubbedResult = [sampleFriend]
        let vm = makeVM(scoreReader: scoreReader, friendsReader: friendsReader)

        await vm.load()

        guard case .unavailable = vm.scoreState else {
            Issue.record("Expected score .unavailable"); return
        }
        guard case .loaded(let friends) = vm.friendsState else {
            Issue.record("Expected friends .loaded; got \(vm.friendsState)"); return
        }
        #expect(friends.count == 1)
    }

    // MARK: - toggleSaved()

    @Test("toggleSaved() optimistically flips isSaved")
    func toggleSavedFlipsIsSaved() async {
        let savedClient = StubSavedEventsClient()
        savedClient.stubbedIsSaved = false
        let vm = makeVM(savedClient: savedClient)

        vm.toggleSaved()
        // Optimistic flip should be immediate (before any await)
        #expect(vm.isSaved == true)

        // Let the toggle Task complete so cleanup runs before the test exits.
        try? await Task.sleep(for: .milliseconds(50))
    }

    @Test("toggleSaved() calls setSaved on the client")
    func toggleSavedCallsClient() async {
        let savedClient = StubSavedEventsClient()
        savedClient.stubbedIsSaved = false
        let vm = makeVM(savedClient: savedClient)

        vm.toggleSaved()
        // Allow the Task to complete.
        try? await Task.sleep(for: .milliseconds(50))

        #expect(savedClient.setSavedCalls.count == 1)
        #expect(savedClient.setSavedCalls[0].saved == true)
        #expect(savedClient.setSavedCalls[0].eventID == sampleEvent.id)
    }

    @Test("toggleSaved() reverts isSaved and sets saveError on failure")
    func toggleSavedRevertsOnFailure() async {
        struct TestError: Error {}
        let savedClient = StubSavedEventsClient()
        savedClient.stubbedIsSaved = false
        savedClient.stubbedError = TestError()
        let vm = makeVM(savedClient: savedClient)

        vm.toggleSaved()
        // Allow the Task to complete and revert.
        try? await Task.sleep(for: .milliseconds(100))

        #expect(vm.isSaved == false) // Reverted back to original
        #expect(vm.saveError != nil)
        #expect(vm.saveError?.variant == .error)
    }

    @Test("toggleSaved() debounces duplicate taps while in-flight")
    func toggleSavedDebounces() async {
        let savedClient = StubSavedEventsClient()
        savedClient.stubbedIsSaved = false
        let vm = makeVM(savedClient: savedClient)

        vm.toggleSaved()
        vm.toggleSaved() // Second tap should be ignored
        try? await Task.sleep(for: .milliseconds(50))

        // Only one call should have been made.
        #expect(savedClient.setSavedCalls.count == 1)
    }
}

@MainActor
@Suite("EventDetailViewModel reappear (#82)")
struct EventDetailReappearTests {
    @Test("a second load keeps loaded sections when the readers now fail")
    func reappearWhileOfflineKeepsContent() async {
        let scoreReader = StubEventScoreReader()
        let friendsReader = StubFriendsReader()
        let vm = makeVM(scoreReader: scoreReader, friendsReader: friendsReader)
        await vm.load()
        scoreReader.stubbedError = URLError(.notConnectedToInternet)
        friendsReader.stubbedError = URLError(.notConnectedToInternet)
        await vm.load()
        #expect(vm.scoreState.isLoaded)
        #expect(vm.friendsState.isLoaded)
        #expect(vm.isLookupSettled)
    }

    @Test("first load failure is unavailable and a later load recovers")
    func failureThenRecovery() async {
        let scoreReader = StubEventScoreReader()
        scoreReader.stubbedError = URLError(.notConnectedToInternet)
        let vm = makeVM(scoreReader: scoreReader)
        await vm.load()
        #expect(!vm.scoreState.isLoaded)
        scoreReader.stubbedError = nil
        await vm.load()
        #expect(vm.scoreState.isLoaded)
    }
}
