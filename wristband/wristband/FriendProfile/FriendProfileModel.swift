//
//  FriendProfileModel.swift
//  wristband
//
//  Value types and pure calculations for Friend profile (F7-05). Foundation only.
//  Every number comes from RLS-filtered reads: your own wristbands and the wristbands of
//  theirs you are allowed to see. Nothing here can count what you can't see.
//

import Foundation

// MARK: - Navigation value

/// What a screen knows about a person before Friend profile loads. Pushed by value.
struct FriendRef: Hashable, Identifiable, Sendable {
    let id: UUID
    let displayName: String?
    let username: String?
    var avatarURL: URL? = nil
}

// MARK: - Header

struct FriendHeader: Equatable, Sendable {
    let userID: UUID
    let username: String?
    let displayName: String?
    let city: String?
    let avatarURL: URL?

    init(userID: UUID, username: String?, displayName: String?, city: String?, avatarURL: URL? = nil) {
        self.userID = userID
        self.username = username
        self.displayName = displayName
        self.city = city
        self.avatarURL = avatarURL
    }

    /// Seeds the header from what the previous screen knew. The city arrives with the load.
    init(ref: FriendRef) {
        self.init(userID: ref.id, username: ref.username, displayName: ref.displayName, city: nil, avatarURL: ref.avatarURL)
    }

    /// Trimmed display name, else username, else "Someone".
    var name: String {
        Self.nonEmpty(displayName) ?? Self.nonEmpty(username) ?? "Someone"
    }

    var firstName: String {
        name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? name
    }

    /// First letter of the first two words, uppercased. One letter for a single word.
    var initials: String {
        String(name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)).uppercased()
    }

    /// "@maya", or nil when there is no username.
    nonisolated var handle: String? {
        Self.nonEmpty(username).map { "@\($0)" }
    }

    /// "Edmonton · follows you", "Edmonton", "follows you", or nil when both are empty.
    func subtitle(followsYou: Bool) -> String? {
        let parts = [Self.nonEmpty(city), followsYou ? "follows you" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "More of Maya's nights" under the ones you share, else "Maya's nights".
    func wristbandsTitle(hasCommon: Bool) -> String { "\(hasCommon ? "More of " : "")\(firstName)'s nights" }

    nonisolated private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

// MARK: - In common

/// A show you both logged.
struct CommonShow: Identifiable, Equatable, Sendable {
    let event: Event
    let theirScore: Int?
    let myScore: Int?
    var id: UUID { event.id }
}

struct FriendStats: Equatable, Sendable {
    let shows: Int
    let averageText: String
    let inCommon: Int

    /// "31 shows · 8.6 average", without the average when nothing is rated.
    var summary: String {
        [ProfileInsights.showsText(shows), averageText == "–" ? nil : "\(averageText) average"]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

enum FriendInsights {

    /// Shows in both lists, matched by `event.id` only (two events with the same name don't match).
    /// Newest first, ties broken by name.
    static func common(mine: [ProfileWristband], theirs: [ProfileWristband]) -> [CommonShow] {
        let myScores = Dictionary(mine.map { ($0.event.id, $0.score) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<UUID>()
        return theirs
            .compactMap { item -> CommonShow? in
                guard let myScore = myScores[item.event.id], seen.insert(item.event.id).inserted else { return nil }
                return CommonShow(event: item.event, theirScore: item.score, myScore: myScore)
            }
            .sorted {
                $0.event.startsAt != $1.event.startsAt ? $0.event.startsAt > $1.event.startsAt : $0.event.name < $1.event.name
            }
    }

    /// A side-by-side tower: shared shows in their colour, the rest grey. Shared shows are kept first
    /// when there are more than `limit`, so the colour never drops out of an old friendship.
    static func tower(of items: [ProfileWristband], shared: Set<UUID>, limit: Int = 9) -> [WristbandTower.Band] {
        let newest = items.sorted { $0.event.startsAt > $1.event.startsAt }
        let picked = Set((newest.filter { shared.contains($0.event.id) } + newest.filter { !shared.contains($0.event.id) })
            .prefix(limit).map(\.id))
        return newest.reversed().filter { picked.contains($0.id) }.map {
            WristbandTower.Band(id: $0.id, style: shared.contains($0.event.id) ? $0.wristband.style : nil)
        }
    }

    static func stats(theirs: [ProfileWristband], commonCount: Int) -> FriendStats {
        FriendStats(
            shows: theirs.count,
            averageText: ProfileInsights.averageTenths(theirs.map(\.score)).map(ProfileInsights.formatTenths) ?? "–",
            inCommon: commonCount
        )
    }
}

// MARK: - Fixtures

#if DEBUG
/// Maya Chen from V4Friend.dc.html. "Mine" is `ProfileFixtures.wristbands()`; theirs reuses the same
/// `Event` values, so four shows match: Night Fever (2026), Folk Fest, Glass Coast and Big Quiet.
/// Their Cassette Hearts is a different night with its own event id, so it does not match mine.
enum FriendFixtures {
    static let userID = PreviewFollowsClient.maya // so the follow state in previews matches

    static let ref = FriendRef(id: userID, displayName: "Maya Chen", username: "mayac")

    static let header = FriendHeader(userID: userID, username: "mayac", displayName: "Maya Chen", city: "Edmonton")

    /// Theirs, newest first.
    static func wristbands() -> [ProfileWristband] {
        let mine = ProfileFixtures.wristbands()
        func shared(_ name: String, year: Int? = nil, score: Int, serial: Int) -> ProfileWristband {
            let match = mine.first { $0.event.name == name && (year == nil || $0.event.year == year) }!
            return ProfileWristband(id: fixtureID(serial), score: score, serial: serial, event: match.event, visibility: .everyone)
        }
        let otherNight = Event(
            id: UUID(uuidString: "00000009-0000-0000-0000-000000000001")!,
            name: "Cassette Hearts", venueName: "The Starlite Room", venueCity: "Edmonton",
            startsAt: ISO8601DateFormatter().date(from: "2025-02-14T19:00:00Z")!, year: 2025,
            source: "preview", sourceId: "friend-cassette"
        )
        return [
            shared("Night Fever", year: 2026, score: 10, serial: 5),
            shared("Folk Fest · Day 2", score: 8, serial: 4),
            shared("Glass Coast", score: 9, serial: 3),
            shared("Big Quiet", score: 9, serial: 2),
            ProfileWristband(id: fixtureID(1), score: 8, serial: 1, event: otherNight, visibility: .everyone),
        ]
    }

    private static func fixtureID(_ index: Int) -> UUID {
        UUID(uuidString: "00000008-0000-0000-0000-\(String(format: "%012d", index))")!
    }
}
#endif
