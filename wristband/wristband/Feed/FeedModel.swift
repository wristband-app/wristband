//
//  FeedModel.swift
//  wristband
//
//  Data types for the Feed (F7-02): the scope control, one friend's wristband (`FeedItem`)
//  and the short relative time shown on each card (`FeedTime`).
//

import Foundation

/// The Friends / Everyone segmented control. Everyone is not live in the MVP (no public feed).
enum FeedScope: String, CaseIterable, Identifiable {
    case friends, everyone

    var id: String { rawValue }

    var title: String {
        switch self {
        case .friends: return "Friends"
        case .everyone: return "Everyone"
        }
    }
}

/// One wristband logged by someone the viewer follows.
struct FeedItem: Identifiable, Hashable, Sendable {
    /// `wristbands.id`.
    let id: UUID
    let ownerID: UUID
    let ownerDisplayName: String?
    let ownerUsername: String?
    let score: Int
    let note: String?
    let createdAt: Date
    let event: Event
    var ownerAvatarURL: URL? = nil

    /// Trimmed display name, else username, else "Someone".
    var ownerName: String {
        Self.nonEmpty(ownerDisplayName) ?? Self.nonEmpty(ownerUsername) ?? "Someone"
    }

    var ownerFirstName: String {
        ownerName.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ownerName
    }

    /// First letter of the first two words, uppercased. One letter for a single word.
    var initials: String {
        let letters = ownerName.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)
        return String(letters).uppercased()
    }

    /// Nil when the note is empty after trimming.
    var trimmedNote: String? { Self.nonEmpty(note) }

    var wristband: Wristband {
        Wristband(eventName: event.name, venueName: event.venueName, date: event.startsAt, score: score, serial: nil)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

/// How long ago a wristband was logged. `label` is the short visible text, `spokenLabel` is for VoiceOver.
enum FeedTime {

    static func label(for date: Date, now: Date, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        switch bucket(for: date, now: now, calendar: calendar) {
        case .now: return "now"
        case .minutes(let count): return "\(count)m"
        case .hours(let count): return "\(count)h"
        case .weekday: return style(calendar, locale).weekday(.abbreviated).format(date)
        case .sameYear: return style(calendar, locale).month(.abbreviated).day().format(date)
        case .earlier: return style(calendar, locale).month(.abbreviated).day().year().format(date)
        }
    }

    static func spokenLabel(for date: Date, now: Date, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        switch bucket(for: date, now: now, calendar: calendar) {
        case .now: return "just now"
        case .minutes(let count): return "\(count) \(count == 1 ? "minute" : "minutes") ago"
        case .hours(let count): return "\(count) \(count == 1 ? "hour" : "hours") ago"
        case .weekday: return style(calendar, locale).weekday(.wide).format(date)
        case .sameYear: return style(calendar, locale).month(.wide).day().format(date)
        case .earlier: return style(calendar, locale).month(.wide).day().year().format(date)
        }
    }

    private enum Bucket { case now, minutes(Int), hours(Int), weekday, sameYear, earlier }

    private static func bucket(for date: Date, now: Date, calendar: Calendar) -> Bucket {
        let seconds = now.timeIntervalSince(date) // negative for clock skew: treated as "now"
        if seconds < 60 { return .now }
        if seconds < 3_600 { return .minutes(Int(seconds / 60)) }
        if seconds < 86_400 { return .hours(Int(seconds / 3_600)) }
        if seconds < 7 * 86_400 { return .weekday }
        return calendar.component(.year, from: date) == calendar.component(.year, from: now) ? .sameYear : .earlier
    }

    private static func style(_ calendar: Calendar, _ locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
}

// MARK: - Fixtures

#if DEBUG
enum FeedFixtures {
    private static func id(_ kind: Int, _ index: Int) -> UUID {
        UUID(uuidString: "0000000\(kind)-0000-0000-0000-\(String(format: "%012d", index))")!
    }

    private static func event(_ index: Int, _ name: String, _ venue: String, _ iso: String) -> Event {
        let startsAt = ISO8601DateFormatter().date(from: iso)!
        return Event(
            id: id(7, index), name: name, venueName: venue, venueCity: "Edmonton", startsAt: startsAt,
            year: Calendar(identifier: .gregorian).component(.year, from: startsAt),
            source: "preview", sourceId: "feed-\(index)"
        )
    }

    /// Mirrors V4Home: Maya Chen, Dev Patel, Sam Okafor.
    static func items(now: Date = Date()) -> [FeedItem] {
        [
            FeedItem(
                id: id(1, 0), ownerID: id(3, 0), ownerDisplayName: "Maya Chen", ownerUsername: "maya",
                score: 9, note: "Three encores and the whole floor still wanted more. The lights during the last song were unreal.",
                createdAt: now.addingTimeInterval(-2 * 3_600),
                event: event(0, "Night Fever", "Rogers Place", "2026-11-07T19:00:00Z")
            ),
            FeedItem(
                id: id(1, 1), ownerID: id(3, 1), ownerDisplayName: "Dev Patel", ownerUsername: "dev",
                score: 7, note: nil, createdAt: now.addingTimeInterval(-26 * 3_600),
                event: event(1, "Low Satellites", "The Starlite Room", "2026-10-31T19:00:00Z")
            ),
            FeedItem(
                id: id(1, 2), ownerID: id(3, 2), ownerDisplayName: "Sam Okafor", ownerUsername: "sam",
                score: 9, note: "Sunset set on the hill. Worth the sunburn.",
                createdAt: now.addingTimeInterval(-4 * 86_400),
                event: event(2, "Folk Fest · Day 2", "Gallagher Park", "2026-08-08T19:00:00Z")
            ),
        ]
    }

    static func thisWeek() -> [Event] {
        [
            event(10, "Paper Lanterns", "Midway", "2026-11-27T19:00:00Z"),
            event(11, "Juniper Static", "The Starlite Room", "2026-11-28T19:00:00Z"),
            event(12, "Field Notes", "Winspear Centre", "2026-12-04T19:00:00Z"),
        ]
    }
}
#endif
