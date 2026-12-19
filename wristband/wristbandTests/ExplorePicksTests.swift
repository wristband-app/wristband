import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("Explore recommendations")
struct ExplorePicksTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let viewer = UUID()

    private func event(_ name: String, category: EventCategory = .concert, offset: Double = 3600) -> ExploreEvent {
        ExploreEvent(id: UUID(), name: name, category: category, venueName: "Hall",
                     latitude: 53, longitude: -113, startsAt: now.addingTimeInterval(offset))
    }

    @Test func onlyRequestsUpcomingConcertsFromTheFilteredList() throws {
        let upcoming = event("Upcoming")
        let events = [event("Past", offset: -1), upcoming, event("Festival", category: .festival)]
        let request = try #require(ExplorePickRequest(viewer: viewer, events: events, now: now, stacked: false))
        #expect(request.eventIDs == [upcoming.id])
        #expect(ExplorePickRequest(viewer: nil, events: events, now: now, stacked: false) == nil)
        #expect(ExplorePickRequest(viewer: viewer, events: events, now: now, stacked: true) == nil)
        #expect(ExplorePickRequest(viewer: viewer, events: [], now: now, stacked: false) == nil)
    }

    @Test func splitPreservesRankingAndLeavesEachCardExactlyOnce() throws {
        let first = event("First"), second = event("Second"), third = event("Third")
        let events = [first, second, third]
        let request = try #require(ExplorePickRequest(viewer: viewer, events: events, now: now, stacked: false))
        let direct = ExplorePick(id: third.id, reason: "You follow Third")
        let related = ExplorePick(id: first.id, reason: "Matches your interest in rock")
        let picks = ExplorePicks(request: request, matches: [direct, related, direct, .init(id: UUID(), reason: "Outside")])
        let split = picks.sections(for: request, events: events)
        #expect(split.featured == [direct, related])
        #expect(split.rest == [second])
        #expect(ExplorePicks(request: request, matches: []).sections(for: request, events: events).rest == events)
    }

    @Test func changingViewerOrResultsInvalidatesOldReasons() throws {
        let events = [event("Artist")]
        let request = try #require(ExplorePickRequest(viewer: viewer, events: events, now: now, stacked: false))
        let id = try #require(request.eventIDs.first)
        let picks = ExplorePicks(request: request, matches: [.init(id: id, reason: "You logged Artist")])
        let other = ExplorePickRequest(viewer: UUID(), events: events, now: now, stacked: false)
        let changed = ExplorePickRequest(viewer: viewer, events: events + [event("New")], now: now, stacked: false)
        for key in [other, changed, nil] {
            let split = picks.sections(for: key, events: events)
            #expect(split.featured.isEmpty)
            #expect(split.rest == events)
        }
    }
}
