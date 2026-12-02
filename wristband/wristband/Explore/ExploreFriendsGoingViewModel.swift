//
//  ExploreFriendsGoingViewModel.swift
//  wristband
//
//  Loads the followed people going to one event (issue #156).
//

import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class ExploreFriendsGoingViewModel {

    enum State: Equatable {
        case loading
        case loaded([PersonResult])
        case empty
        case failed
    }

    private(set) var state: State = .loading

    private let eventID: UUID
    private let repository: any ExploreRepository

    init(eventID: UUID, repository: any ExploreRepository = SupabaseExploreRepository.live) {
        self.eventID = eventID
        self.repository = repository
    }

    func load() async {
        do {
            let people = try await repository.friendsGoing(eventID: eventID)
            state = people.isEmpty ? .empty : .loaded(people)
        } catch is CancellationError {
        } catch {
            state = .failed
            exploreLogger.error("Could not load friends going: \(error)")
        }
    }

    func retry() async {
        state = .loading
        await load()
    }
}
