//
//  FeedModel.swift
//  wristband
//
import Foundation

struct DiscoverStory: Identifiable, Decodable, Equatable, Sendable {
    let event: Event
    let photos: [WristbandPhoto]
    var id: UUID { event.id }
}

struct ArtistPost: Equatable, Sendable {
    let event: Event
    let createdAt: Date
    let average: Double?
    let photos: [WristbandPhoto]
}

enum FeedPost: Identifiable, Equatable, Sendable {
    case community(FeedItem)
    case artist(ArtistPost)

    nonisolated enum ID: Hashable, Sendable {
        case community(UUID)
        case artist(UUID)

        var uuid: UUID {
            switch self {
            case .community(let id), .artist(let id): id
            }
        }
    }

    var id: ID {
        switch self {
        case .community(let item): .community(item.id)
        case .artist(let post): .artist(post.event.id)
        }
    }

    var event: Event {
        switch self {
        case .community(let item): item.event
        case .artist(let post): post.event
        }
    }
}

/// One card in the feed: everyone you can see who was at a show, or an artist's show.
enum FeedCard: Identifiable, Equatable {
    case show(FeedShow)
    case artist(ArtistPost)

    var id: FeedPost.ID {
        switch self {
        case .show(let show): .community(show.lead.id)
        case .artist(let post): .artist(post.event.id)
        }
    }

    /// Posts about the same show share a card, in the place of the newest one. The show's own
    /// (artist) card steps aside when people you can see were there.
    static func grouped(_ posts: [FeedPost]) -> [FeedCard] {
        var cards: [FeedCard] = []
        var seats: [UUID: Int] = [:]
        for post in posts {
            switch post {
            case .artist(let artist):
                cards.append(.artist(artist))
            case .community(let item):
                if let seat = seats[item.event.id], case .show(var show) = cards[seat] {
                    show.posts.append(item)
                    cards[seat] = .show(show)
                } else {
                    seats[item.event.id] = cards.count
                    cards.append(.show(FeedShow(posts: [item])))
                }
            }
        }
        return cards.filter { card in
            if case .artist(let post) = card { seats[post.event.id] == nil } else { true }
        }
    }
}

struct FeedShow: Equatable {
    /// Newest first, never empty.
    var posts: [FeedItem]

    /// The post the note, likes and replies belong to: the newest with something to say.
    var lead: FeedItem { posts.first { $0.trimmedNote != nil } ?? posts[0] }
    var event: Event { posts[0].event }
    var newest: Date { posts[0].createdAt }
    var photos: [WristbandPhoto] { posts.flatMap(\.photos) }

    /// "Maya Chen", "Maya and Dev", "Maya, Dev and Sam", "Maya, Dev and 3 more".
    var names: String {
        let first = posts.map(\.ownerFirstName)
        return switch first.count {
        case 1: posts[0].ownerName
        case 2: "\(first[0]) and \(first[1])"
        case 3: "\(first[0]), \(first[1]) and \(first[2])"
        default: "\(first[0]), \(first[1]) and \(first.count - 2) more"
        }
    }

    /// The average when two or more people rated it.
    var average: String? {
        let scores = posts.compactMap(\.score)
        guard scores.count > 1 else { return nil }
        let mean = Double(scores.reduce(0, +)) / Double(scores.count)
        return mean.formatted(.number.precision(.fractionLength(0...1)))
    }

    var wristband: Wristband {
        Wristband(eventName: event.name, venueName: event.venueName, date: event.startsAt,
                  score: posts.compactMap(\.score).first, serial: nil, eventID: event.id)
    }
}

/// "Were you there?": a show you said you were going to that has now happened.
enum LastNight {
    /// How far back the feed still asks.
    static let window: TimeInterval = 7 * 86_400
    /// Long enough for the show to be over.
    static let showLength: TimeInterval = 3 * 3_600

    static func overline(for date: Date, now: Date, calendar: Calendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return switch days {
        case ...0: "Tonight"
        case 1: "Last night"
        default: "On \(date.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide)))"
        }
    }
}

/// One visible wristband in the community feed.
struct FeedItem: Identifiable, Equatable, Sendable {
    /// `wristbands.id`.
    let id: UUID
    let ownerID: UUID
    let ownerDisplayName: String?
    let ownerUsername: String?
    let score: Int?
    let note: String?
    let createdAt: Date
    let event: Event
    var ownerAvatarURL: URL? = nil
    var photos: [WristbandPhoto] = []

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
        Wristband(eventName: event.name, venueName: event.venueName, date: event.startsAt, score: score,
                  serial: nil, eventID: event.id)
    }

    var owner: FriendRef {
        FriendRef(id: ownerID, displayName: ownerDisplayName, username: ownerUsername, avatarURL: ownerAvatarURL)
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

    /// Three friends at the same show.
    static func crowd(now: Date = Date(), photos: [WristbandPhoto] = []) -> [FeedItem] {
        let items = items(now: now)
        return zip(items, [9, 10, 9]).map { item, score in
            FeedItem(id: item.id, ownerID: item.ownerID, ownerDisplayName: item.ownerDisplayName,
                     ownerUsername: item.ownerUsername, score: score, note: item.note, createdAt: items[0].createdAt,
                     event: items[0].event, photos: item.id == items[0].id ? photos : [])
        }
    }
}
#endif
