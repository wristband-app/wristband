import Foundation

struct ExplorePick: Decodable, Equatable, Identifiable, Sendable {
    let id: UUID
    let reason: String
}

struct ExplorePickRequest: Equatable, Sendable {
    let viewer: UUID
    let eventIDs: [UUID]

    init?(viewer: UUID?, events: [ExploreEvent], now: Date, stacked: Bool) {
        guard let viewer, !stacked else { return nil }
        let ids = events.filter { $0.category == .concert && $0.startsAt > now }.map(\.id)
        guard !ids.isEmpty else { return nil }
        self.viewer = viewer
        eventIDs = ids
    }
}

struct ExplorePicks {
    let request: ExplorePickRequest
    let matches: [ExplorePick]

    /// Use the current cards so optimistic saves and RSVPs survive ranking.
    func sections(for current: ExplorePickRequest?, events: [ExploreEvent]) -> (featured: [ExplorePick], rest: [ExploreEvent]) {
        guard current == request else { return ([], events) }
        let eligible = Set(request.eventIDs)
        var seen = Set<UUID>()
        let featured = matches.filter { eligible.contains($0.id) && seen.insert($0.id).inserted }
        return (featured, events.filter { !seen.contains($0.id) })
    }
}
