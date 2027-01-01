//
//  SearchModel.swift
//  wristband
//
//  Domain types for map search (F-SEARCH slice 1, issue #177): typeahead hits, suggested artists
//  and an artist's dated shows. No UI and no Supabase import; `SearchRepository.swift` maps the
//  RPC rows onto these.
//

import CoreLocation
import Foundation

// MARK: - Constants

enum SearchConstants {
    static let suggestLimit = 5
    /// `search_suggest` needs two characters.
    static let minimumQueryLength = 2
    /// The most rows the full search shows (the RPC's cap).
    static let expandedLimit = 20
    static let suggestedArtistsLimit = 5
}

enum LoadState: Equatable, Sendable {
    case idle, loading, loaded, failed
}

/// The search card's Artists / Shows / All picker. Search opens on Artists; venues are found under All.
enum SearchScope: String, CaseIterable, Identifiable, Sendable {
    case artists, shows, all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .artists: "Artists"
        case .shows: "Shows"
        }
    }

    /// What the RPC is asked for. All sends none.
    var kinds: Set<SearchHitKind> {
        switch self {
        case .all: []
        case .artists: [.artist]
        case .shows: [.show]
        }
    }

    func matches(_ hit: SearchHit) -> Bool { kinds.isEmpty || kinds.contains(hit.kind) || hit.isUnderArtist }
}

/// The quick chips on the suggest card. Each changes one Explore filter dimension.
enum SearchQuickFilter: CaseIterable, Identifiable, Sendable {
    case tonight, thisWeekend, festivals, clubNights, free

    var id: Self { self }

    var title: String {
        switch self {
        case .tonight: "Tonight"
        case .thisWeekend: "This weekend"
        case .festivals: "Festivals"
        case .clubNights: "Club nights"
        case .free: "Free"
        }
    }
}

// MARK: - Calendar date

/// A calendar date with no time zone: the day a show happened where it happened.
struct ShowDay: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    /// Parses "yyyy-MM-dd"; anything else, including a date that doesn't exist, is nil.
    init?(isoDate: String) {
        let parts = isoDate.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: day)),
              Self.calendar.dateComponents([.year, .month, .day], from: date) == DateComponents(year: year, month: month, day: day)
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// 1 is Sunday. Gregorian in UTC, never the device time zone: the date is where the show happened.
    var weekday: Int {
        let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
        return Self.calendar.component(.weekday, from: date)
    }

    static func < (lhs: ShowDay, rhs: ShowDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    private var date: Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    /// "AUG". Formatted in UTC so the show's own day never shifts with the device time zone.
    func monthAbbreviation(locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(timeZone: Self.calendar.timeZone).locale(locale).month(.abbreviated))
            .uppercased(with: locale)
    }

    /// "13", zero-padded: "03".
    var dayText: String { String(format: "%02d", day) }

    /// "Aug 13".
    func shortText(locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(timeZone: Self.calendar.timeZone).locale(locale).month(.abbreviated).day())
    }

    /// "Thu".
    func weekdayAbbreviation(locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(timeZone: Self.calendar.timeZone).locale(locale).weekday(.abbreviated))
    }

    /// "Thursday, August 13, 2026".
    func spokenText(locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(timeZone: Self.calendar.timeZone).locale(locale).weekday(.wide).month(.wide).day().year())
    }
}

// MARK: - Typeahead

enum SearchHitKind: String, Sendable {
    case artist, show, venue
}

struct SearchHit: Identifiable, Equatable, Sendable {
    /// "artist:<uuid>", "show:<uuid>" or "venue:<lower name>|<lower city>".
    let id: String
    let kind: SearchHitKind
    var entityID: UUID? = nil
    let title: String
    var meta: String = ""
    /// The artist a show or artist hit opens.
    var artistID: UUID? = nil
    /// Thumb, else image; https only.
    var imageURL: URL? = nil
    var startsAt: Date? = nil
    var day: ShowDay? = nil
    var isPast = false
    var venueName: String? = nil
    var city: String? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    var onTour = false
    var isFollowing = false
    var myScore: Int? = nil
    /// A show found by typing an artist and a city. Listed under its artist in every scope.
    var isUnderArtist = false
}

extension SearchHit {

    /// Under its artist a show is named by its city; on its own it names the artist too.
    var rowTitle: String {
        guard isUnderArtist else { return title }
        return city ?? venueName ?? title
    }

    /// The artist this hit opens: the artist itself, or the artist behind a show. A venue has none.
    var artistRef: ArtistRef? {
        switch kind {
        case .artist:
            guard let id = artistID ?? entityID else { return nil }
            return ArtistRef(id: id, name: title, imageURL: imageURL, onTour: onTour, isFollowing: isFollowing)
        case .show:
            guard let id = artistID else { return nil }
            // "Daniel Caesar · Edmonton" names the artist before the last " · ".
            let name = title.range(of: " · ", options: .backwards).map { String(title[..<$0.lowerBound]) } ?? title
            return ArtistRef(id: id, name: name, imageURL: imageURL, onTour: onTour, isFollowing: isFollowing)
        case .venue:
            return nil
        }
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// "Daniel Caesar, Edmonton, Rogers Place, Past show, Thursday, August 13, 2026".
    func accessibilityLabel(locale: Locale = .current) -> String {
        var parts = [title, meta].filter { !$0.isEmpty }.map { $0.replacingOccurrences(of: " · ", with: ", ") }
        if kind == .show, let day { parts.append(day.spokenText(locale: locale)) }
        return parts.joined(separator: ", ")
    }
}

extension SuggestedArtist {

    /// The same row a typed match gets, so the list looks alike before and after typing.
    var hit: SearchHit {
        SearchHit(
            id: "artist:\(artist.id.uuidString.lowercased())", kind: .artist, entityID: artist.id, title: artist.name,
            meta: reasonText + (artist.onTour && reason != .onTour ? " · On tour" : ""),
            artistID: artist.id, imageURL: artist.thumbURL ?? artist.imageURL,
            onTour: artist.onTour, isFollowing: artist.isFollowing
        )
    }

    /// "Maya loves", "Near you" or "On tour".
    var reasonText: String {
        switch reason {
        case .friendLoves(let friend):
            let name = friend.displayName?.split(separator: " ").first.map(String.init) ?? friend.username ?? "A friend"
            return "\(name) loves"
        case .nearYou: return "Near you"
        case .onTour: return "On tour"
        }
    }
}

struct SearchSuggestQuery: Hashable, Sendable {
    var text: String
    var limit = SearchConstants.suggestLimit
    /// Empty means every kind.
    var kinds: Set<SearchHitKind> = []
    var nearLatitude: Double? = nil
    var nearLongitude: Double? = nil
}

// MARK: - Artists

struct ArtistRef: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    var imageURL: URL? = nil
    var thumbURL: URL? = nil
    var onTour = false
    var isFollowing = false
}

enum SuggestionReason: Hashable, Sendable {
    case friendLoves(friend: FriendRef)
    case nearYou
    case onTour
}

struct SuggestedArtist: Identifiable, Hashable, Sendable {
    let artist: ArtistRef
    let reason: SuggestionReason
    var id: UUID { artist.id }
}

// MARK: - Artist shows

enum ShowPeriod: String, CaseIterable, Identifiable, Sendable {
    case all, upcoming, past

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .upcoming: "Upcoming"
        case .past: "Past"
        }
    }
}

enum ShowSort: String, CaseIterable, Sendable {
    case newest, oldest, closest

    var title: String {
        switch self {
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .closest: "Closest"
        }
    }
}

struct ArtistShowsQuery: Hashable, Sendable {
    let artistID: UUID
    var year: Int? = nil
    var period: ShowPeriod = .all
    var nearMe = false
    var sort: ShowSort = .newest
    var nearLatitude: Double? = nil
    var nearLongitude: Double? = nil
}

/// One row per calendar date.
struct ArtistShow: Identifiable, Hashable, Sendable {
    /// The representative event.
    let id: UUID
    let name: String
    let venueName: String
    var city: String? = nil
    var region: String? = nil
    /// ISO 3166-1 alpha-2, "CA".
    var country: String? = nil
    var tourName: String? = nil
    var isFestival = false
    let startsAt: Date
    let day: ShowDay
    var isPast = false
    var latitude: Double? = nil
    var longitude: Double? = nil
    var distanceMeters: Double? = nil
    var myScore: Int? = nil
    var myWristbandID: UUID? = nil
    /// At most two people, most recent first.
    var friendsThere: [FriendRef] = []
    var friendsThereCount = 0
}

struct SimilarShow: Identifiable, Equatable, Sendable {
    let id: UUID
    let artistName: String
    let venueName: String
    let venueCity: String?
    let day: ShowDay
    let sharedGenre: String

    var venue: String {
        [venueName, venueCity].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
