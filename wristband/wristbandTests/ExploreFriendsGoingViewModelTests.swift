//
//  ExploreFriendsGoingViewModelTests.swift
//  wristbandTests
//
//  The Friends going list states (issue #156).
//

import Testing
import Foundation
@testable import wristband

private struct FriendsFailure: Error {}

private final class StubFriendsRepository: ExploreRepository, @unchecked Sendable {
    var results: [Result<[PersonResult], Error>]
    private(set) var requestedEventIDs: [UUID] = []

    init(_ results: [Result<[PersonResult], Error>]) { self.results = results }

    func events(_ query: ExploreQuery) async throws -> [ExploreEvent] { [] }
    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent] { [] }
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {}
    func picks(for request: ExplorePickRequest) async throws -> [ExplorePick] { [] }
    func myCity() async throws -> String? { nil }
    func friendsGoing(eventID: UUID) async throws -> [PersonResult] {
        requestedEventIDs.append(eventID)
        return try results[min(requestedEventIDs.count, results.count) - 1].get()
    }
}

private let maya = PersonResult(id: UUID(), username: "maya", displayName: "Maya Chen", avatarURL: nil, city: nil)

@MainActor
@Suite("ExploreFriendsGoingViewModel")
struct ExploreFriendsGoingViewModelTests {

    @Test func startsLoadingThenLoadsThePeople() async {
        let eventID = UUID()
        let repository = StubFriendsRepository([.success([maya])])
        let model = ExploreFriendsGoingViewModel(eventID: eventID, repository: repository)
        #expect(model.state == .loading)
        await model.load()
        #expect(model.state == .loaded([maya]))
        #expect(repository.requestedEventIDs == [eventID])
    }

    @Test func noOneGoingIsEmpty() async {
        let model = ExploreFriendsGoingViewModel(eventID: UUID(), repository: StubFriendsRepository([.success([])]))
        await model.load()
        #expect(model.state == .empty)
    }

    @Test func aFailureCanBeRetried() async {
        let repository = StubFriendsRepository([.failure(FriendsFailure()), .success([maya])])
        let model = ExploreFriendsGoingViewModel(eventID: UUID(), repository: repository)
        await model.load()
        #expect(model.state == .failed)
        await model.retry()
        #expect(model.state == .loaded([maya]))
    }
}
