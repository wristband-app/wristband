//
//  StubSearchRepository.swift
//  wristbandTests
//
//  Queued `suggest` results (the last repeats), recorded queries, and gated calls that record whether they
//  were cancelled by the time they were released.
//

import Foundation
@testable import wristband

final class StubSearchRepository: SearchRepository, @unchecked Sendable {
    struct Failure: Error {}

    var results: [Result<[SearchHit], Error>]
    var suggestedResult: Result<[SuggestedArtist], Error> = .success([])
    private(set) var queries: [SearchSuggestQuery] = []
    private(set) var wasCancelled: [Bool] = []
    private(set) var suggestedCalls = 0
    private var gatesToHold = 0
    private var held: [CheckedContinuation<Void, Never>] = []

    init(_ results: [Result<[SearchHit], Error>] = [.success([])]) { self.results = results }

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

    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] { [] }
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool { following }
}
