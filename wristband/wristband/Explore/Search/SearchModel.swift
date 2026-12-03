//
//  SearchModel.swift
//  wristband
//
//  Domain types for map search (F-SEARCH slice 1, issue #177): typeahead hits, suggested artists
//  and an artist's dated shows. No UI and no Supabase import; `SearchRepository.swift` maps the
//  RPC rows onto these.
//

import Foundation

// MARK: - Constants

enum SearchConstants {
    /// The "Near me" radius from the search spec; the server uses the same 300 km.
    static let nearRadiusMeters: Double = 300_000
    static let suggestLimit = 5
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

enum ShowPeriod: String, Sendable {
    case all, upcoming, past
}

enum ShowSort: String, Sendable {
    case newest, oldest, closest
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
