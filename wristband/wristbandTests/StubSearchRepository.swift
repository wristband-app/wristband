//
//  StubSearchRepository.swift
//  wristbandTests
//
//  Queued `suggest` results (the last repeats), recorded queries, and gated calls that record whether they
//  were cancelled by the time they were released.
//

import Foundation
import Testing
@testable import wristband

final class StubSearchRepository: SearchRepository, @unchecked Sendable {
    struct Failure: Error {}

    var results: [Result<[SearchHit], Error>]
    var suggestedResult: Result<[SuggestedArtist], Error> = .success([])
    private(set) var queries: [SearchSuggestQuery] = []
    private(set) var wasCancelled: [Bool] = []
    private(set) var suggestedCalls = 0
    /// Queued `artistShows` answers; the last repeats.
    var artistShowsResults: [Result<[ArtistShow], Error>] = [.success([])]
    private(set) var showQueries: [ArtistShowsQuery] = []
    private var showGates = 0
    private var heldShows: [CheckedContinuation<Void, Never>] = []
    var followResult: Result<Bool, Error>?
    private(set) var followCalls: [Bool] = []
    private var followGated = false
    private var heldFollows: [CheckedContinuation<Void, Never>] = []
    var eventResult: Result<Event, Error> = .failure(Failure())
    private(set) var eventIDs: [UUID] = []
    private var eventGated = false
    private var heldEvents: [CheckedContinuation<Void, Never>] = []
    private var gatesToHold = 0
    private var held: [CheckedContinuation<Void, Never>] = []

    init(_ results: [Result<[SearchHit], Error>] = [.success([])]) { self.results = results }

    var similarResult: Result<[SimilarShow], Error> = .success([])
    private(set) var similarRequests: [SimilarShowsQuery] = []

    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow] {
        similarRequests.append(query)
        return try similarResult.get()
    }

    var leadingArtist: ArtistRef?
    private(set) var leadingTexts: [String] = []

    func artist(leading text: String) async throws -> ArtistRef? {
        leadingTexts.append(text)
        return leadingArtist
    }

    var genreResult: Result<[String], Error> = .success([])
    private(set) var genreRequests: [UUID] = []

    func artistGenres(artistID: UUID) async throws -> [String] {
        genreRequests.append(artistID)
        return try genreResult.get()
    }

    func gateNextSuggests(_ count: Int) { gatesToHold = count }

    func releaseAll() {
        let waiting = held
        held = []
        waiting.forEach { $0.resume() }
    }

    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit] {
        queries.append(query)
        let index = queries.count - 1
        wasCancelled.append(false)
        let result = results[min(queries.count, results.count) - 1]
        if gatesToHold > 0 {
            gatesToHold -= 1
            await withCheckedContinuation { held.append($0) }
            wasCancelled[index] = Task.isCancelled
        }
        return try result.get()
    }

    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist] {
        suggestedCalls += 1
        return try suggestedResult.get()
    }

    func gateNextArtistShows(_ count: Int = 1) { showGates = count }
    func gateFollow() { followGated = true }
    func gateEvent() { eventGated = true }

    func releaseGates() {
        let all = heldShows + heldFollows + heldEvents
        heldShows = []; heldFollows = []; heldEvents = []
        followGated = false; eventGated = false
        all.forEach { $0.resume() }
    }

    func artistPhoto(id: UUID) async throws -> ArtistPhoto? { nil }
    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] {
        showQueries.append(query)
        let result = artistShowsResults[min(showQueries.count, artistShowsResults.count) - 1]
        if showGates > 0 {
            showGates -= 1
            await withCheckedContinuation { heldShows.append($0) }
        }
        return try result.get()
    }

    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool {
        followCalls.append(following)
        if followGated { await withCheckedContinuation { heldFollows.append($0) } }
        return try (followResult ?? .success(following)).get()
    }

    func event(id: UUID) async throws -> Event {
        eventIDs.append(id)
        if eventGated { await withCheckedContinuation { heldEvents.append($0) } }
        return try eventResult.get()
    }
}

extension ShowDay {
    /// A day from "yyyy-MM-dd"; fails the test rather than crashing on a typo.
    static func require(_ iso: String) throws -> ShowDay { try #require(ShowDay(isoDate: iso)) }
}

/// The nth Daniel Caesar fixture date; fails the test rather than trapping on a bad index.
func fixtureShow(_ index: Int) throws -> ArtistShow {
    let all = SearchFixtures.danielCaesarShows
    return try #require(all.indices.contains(index) ? all[index] : nil)
}
