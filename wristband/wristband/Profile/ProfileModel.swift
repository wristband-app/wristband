//
//  ProfileModel.swift
//  wristband
//
//  Value types and pure calculations for the Profile screen (F5-01).
//  Foundation only. Stats, grouping and taste cards are computed on-device from the
//  current user's wristbands; nothing here reads the clock or `Calendar.current`.
//

import Foundation

// MARK: - Header

struct ProfileHeader: Equatable, Sendable {
    let userID: UUID
    let username: String?
    let displayName: String?
    let city: String?
    var avatarURL: URL? = nil

    /// Trimmed display name, else username, else "You".
    var name: String {
        if let displayName = Self.nonEmpty(displayName) { return displayName }
        if let username = Self.nonEmpty(username) { return username }
        return "You"
    }

    /// "@jordan · Edmonton", "@jordan", or nil when there is no username.
    var handleLine: String? {
        guard let username = Self.nonEmpty(username) else { return nil }
        guard let city = Self.nonEmpty(city) else { return "@\(username)" }
        return "@\(username) · \(city)"
    }

    /// First grapheme of `name`, uppercased.
    var initial: String {
        name.first.map { String($0).uppercased() } ?? ""
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Fixed values for the redacted loading skeleton.
    static let placeholder = ProfileHeader(
        userID: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!,
        username: "username", displayName: "Display name", city: "City"
    )
}

struct FollowCounts: Equatable, Sendable {
    let followers: Int
    let following: Int
}

// MARK: - Wristbands

struct ProfileWristband: Identifiable, Hashable, Sendable {
    /// `wristbands.id`: the stable identity swipe-to-remove (F4-04) deletes by.
    let id: UUID
    let score: Int?
    let serial: Int
    let event: Event
    var category: EventCategory? = nil
    /// Added for the detail screen (F5-02); after `event` so existing call sites still compile.
    var note: String? = nil
    var visibility: LogVisibility = .friends

    /// Same wristband with new edit values. A note that is blank after trimming becomes nil.
    func edited(score: Int?, note: String, visibility: LogVisibility) -> ProfileWristband {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return ProfileWristband(id: id, score: score, serial: serial, event: event, category: category,
                                note: trimmed.isEmpty ? nil : note, visibility: visibility)
    }

    var wristband: Wristband {
        Wristband(
            eventName: event.name,
            venueName: event.venueName,
            date: event.startsAt,
            score: score,
            serial: serial,
            eventID: event.id
        )
    }
}

/// A wristband hidden from Profile while its Undo window is open (F4-04).
struct PendingRemoval: Equatable, Sendable {
    let item: ProfileWristband
    /// Index in `wristbands` at removal; used to put it back where it was.
    let index: Int
}

enum WristbandGrouping: String, CaseIterable, Identifiable {
    case year, venue, score

    var id: String { rawValue }

    var title: String {
        switch self {
        case .year:  "Year"
        case .venue: "Venue"
        case .score: "Score"
        }
    }
}

struct WristbandGroup: Identifiable, Equatable {
    /// "y2026", "v<normalised venue key>", "s1"/"s2"/"s3".
    let id: String
    let title: String
    /// Newest first, never empty.
    let items: [ProfileWristband]

    /// "3 shows · 8.3 avg" / "1 show · 9.0 avg".
    var subtitle: String {
        "\(ProfileInsights.showsText(items.count)) · \(averageText) avg"
    }

    /// "2026, 7 shows, 8.0 average" for VoiceOver.
    var spokenSummary: String {
        "\(title), \(ProfileInsights.showsText(items.count)), \(averageText) average"
    }

    private var averageText: String {
        ProfileInsights.averageTenths(items.map(\.score)).map(ProfileInsights.formatTenths) ?? "–"
    }
}

struct ProfileStats: Equatable {
    let shows: Int
    let artists: Int
    let averageText: String
    let venues: Int

    static let placeholder = ProfileStats(shows: 11, artists: 10, averageText: "8.1", venues: 8)
}

struct TasteCard: Identifiable, Equatable {
    enum Kind { case mostSeen, homeVenue, busiestMonth }
    let kind: Kind
    let label: String
    let value: String
    let detail: String
    var id: Kind { kind }
}

// MARK: - Insights

enum ProfileInsights {

    static func stats(_ items: [ProfileWristband]) -> ProfileStats {
        ProfileStats(
            shows: items.count,
            artists: Set(items.map { normalised($0.event.name) }).count,
            averageText: averageTenths(items.map(\.score)).map(formatTenths) ?? "–",
            venues: Set(items.map { venueKey($0.event) }).count
        )
    }

    static func groups(
        _ items: [ProfileWristband],
        by grouping: WristbandGrouping,
        calendar: Calendar
    ) -> [WristbandGroup] {
        let sorted = newestFirst(items)
        switch grouping {
        case .year:
            let byYear = Dictionary(grouping: sorted) { calendar.component(.year, from: $0.event.startsAt) }
            return byYear.keys.sorted(by: >).map { year in
                WristbandGroup(id: "y\(year)", title: String(year), items: byYear[year] ?? [])
            }
        case .venue:
            let byVenue = Dictionary(grouping: sorted) { venueKey($0.event) }
            return byVenue.map { key, groupItems in
                WristbandGroup(id: "v\(key)", title: groupItems[0].event.venueName, items: groupItems)
            }
            .sorted { lhs, rhs in
                if lhs.items.count != rhs.items.count { return lhs.items.count > rhs.items.count }
                let lhsDate = lhs.items[0].event.startsAt, rhsDate = rhs.items[0].event.startsAt
                if lhsDate != rhsDate { return lhsDate > rhsDate }
                return lhs.title < rhs.title
            }
        case .score:
            let buckets: [(id: String, title: String, matches: (Int?) -> Bool)] = [
                ("s1", "All-timers", { ($0 ?? -1) >= 9 }),
                ("s2", "Solid nights", { $0 == 7 || $0 == 8 }),
                ("s3", "Off nights", { if let score = $0 { score <= 6 } else { false } }),
                ("s4", "Unrated", { $0 == nil }),
            ]
            return buckets.compactMap { bucket in
                let bucketItems = sorted.filter { bucket.matches($0.score) }
                return bucketItems.isEmpty ? nil : WristbandGroup(id: bucket.id, title: bucket.title, items: bucketItems)
            }
        }
    }

    static func tasteCards(_ items: [ProfileWristband], calendar: Calendar, locale: Locale) -> [TasteCard] {
        let sorted = newestFirst(items)
        var cards: [TasteCard] = []

        // Most seen: event name with the most wristbands (>= 2); ties go to the most recent show.
        let byName = Dictionary(grouping: sorted) { normalised($0.event.name) }.values
        if let best = byName.max(by: { ($0.count, $0[0].event.startsAt) < ($1.count, $1[0].event.startsAt) }),
           best.count >= 2 {
            cards.append(TasteCard(kind: .mostSeen, label: "Most seen", value: best[0].event.name,
                                   detail: showsText(best.count)))
        }

        // Home venue: venue with the most wristbands (>= 2); ties go to higher average, then most recent.
        let byVenue = Dictionary(grouping: sorted) { venueKey($0.event) }.values
        func venueRank(_ group: [ProfileWristband]) -> (Int, Int, Date) {
            (group.count, averageTenths(group.map(\.score)) ?? 0, group[0].event.startsAt)
        }
        if let best = byVenue.max(by: { venueRank($0) < venueRank($1) }), best.count >= 2 {
            let average = averageTenths(best.map(\.score)).map(formatTenths) ?? "–"
            cards.append(TasteCard(kind: .homeVenue, label: "Home venue", value: best[0].event.venueName,
                                   detail: "\(showsText(best.count)) · \(average) avg"))
        }

        // Busiest month: month of year across all years (>= 2); ties go to the most recent show.
        let byMonth = Dictionary(grouping: sorted) { calendar.component(.month, from: $0.event.startsAt) }.values
        if let best = byMonth.max(by: { ($0.count, $0[0].event.startsAt) < ($1.count, $1[0].event.startsAt) }),
           best.count >= 2 {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = "LLLL"
            cards.append(TasteCard(kind: .busiestMonth, label: "Busiest month",
                                   value: formatter.string(from: best[0].event.startsAt),
                                   detail: showsText(best.count)))
        }
        return cards
    }

    /// Mean score in tenths, rounded half up with integer maths. Nil when empty.
    static func averageTenths(_ scores: [Int?]) -> Int? {
        let rated = scores.compactMap { $0 }
        guard !rated.isEmpty else { return nil }
        return (20 * rated.reduce(0, +) + rated.count) / (2 * rated.count)
    }

    /// 81 -> "8.1"
    nonisolated static func formatTenths(_ tenths: Int) -> String {
        "\(tenths / 10).\(tenths % 10)"
    }

    /// Trimmed, case- and diacritic-folded.
    static func normalised(_ string: String) -> String {
        string.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// "1 show" / "3 shows".
    static func showsText(_ count: Int) -> String {
        count == 1 ? "1 show" : "\(count) shows"
    }

    // MARK: Private

    private static func venueKey(_ event: Event) -> String {
        normalised(event.venueName) + "|" + normalised(event.venueCity ?? "")
    }

    private static func newestFirst(_ items: [ProfileWristband]) -> [ProfileWristband] {
        items.sorted {
            $0.event.startsAt != $1.event.startsAt ? $0.event.startsAt > $1.event.startsAt : $0.serial > $1.serial
        }
    }
}

// MARK: - Fan stagger

enum FanStagger {
    /// V4Motion "40ms apart".
    static let step: Double = 0.04
    /// Caps long stacks so row 9 onward moves together.
    static let maxDelay: Double = 0.32

    /// `index` is the row's position in the group (1...count-1; the top row never moves).
    /// Expanding: top-down. Collapsing: reverse order, so rows leave the way they came.
    static func delay(index: Int, count: Int, expanding: Bool) -> Double {
        let steps = expanding ? index - 1 : count - 1 - index
        return min(Double(max(steps, 0)) * step, maxDelay)
    }
}

// MARK: - Fixtures

#if DEBUG
/// The 11 wristbands from V4Profile.dc.html, for previews and tests.
enum ProfileFixtures {
    static let userID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    static let header = ProfileHeader(userID: userID, username: "jordan", displayName: "Jordan", city: "Edmonton")

    /// Stable ids, so a previewed removal isn't resurrected by a re-fetch.
    private static func fixtureID(_ kind: Int, _ index: Int) -> UUID {
        UUID(uuidString: "0000000\(kind)-0000-0000-0000-\(String(format: "%012d", index))")!
    }

    static let fixtureNote = "Floor, about ten rows back. The encore went on twenty minutes past curfew and nobody left."

    static func wristbands() -> [ProfileWristband] {
        let rows: [(String, String, String, String, Int)] = [
            ("Night Fever", "Rogers Place", "2026-11-07", "Edmonton", 9),
            ("Low Satellites", "The Starlite Room", "2026-10-31", "Edmonton", 7),
            ("Folk Fest · Day 2", "Gallagher Park", "2026-08-08", "Edmonton", 9),
            ("Harbor Lights", "Commonwealth Stadium", "2026-07-22", "Edmonton", 10),
            ("Afterglow", "Midway", "2026-05-03", "Edmonton", 6),
            ("Glass Coast", "Rogers Place", "2026-04-18", "Edmonton", 8),
            ("Battle of the Bands", "Dinwoodie Lounge", "2026-03-02", "Edmonton", 7),
            ("Big Quiet", "Winspear Centre", "2025-09-12", "Edmonton", 9),
            ("Cassette Hearts", "The Starlite Room", "2025-06-21", "Edmonton", 8),
            ("Moth & Wire", "Union Hall", "2025-01-20", "Edmonton", 8),
            ("Night Fever", "Midway", "2024-08-30", "Edmonton", 8),
        ]
        let formatter = ISO8601DateFormatter()
        return rows.enumerated().map { offset, row in
            let (name, venue, day, city, score) = row
            let startsAt = formatter.date(from: "\(day)T19:00:00Z")!
            let event = Event(
                id: fixtureID(1, offset), name: name, venueName: venue, venueCity: city, startsAt: startsAt,
                year: Calendar(identifier: .gregorian).component(.year, from: startsAt),
                source: "preview", sourceId: "profile-\(offset)"
            )
            return ProfileWristband(
                id: fixtureID(2, offset), score: score, serial: rows.count - offset, event: event,
                note: offset == 0 ? fixtureNote : nil
            )
        }
    }
}
#endif
