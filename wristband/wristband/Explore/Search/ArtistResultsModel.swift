//
//  ArtistResultsModel.swift
//  wristband
//
//  The pure side of artist results (F-SEARCH slice 4, issue #180): the period / Near me / year / sort
//  filters over one fetched array, the counts and year options, the row and pin copy, and the camera
//  geometry (the fit rect and the "dates outside this area" count). No SwiftUI and no network.
//

import CoreLocation
import Foundation
import MapKit

struct ArtistShowFilter: Equatable, Sendable {
    var year: Int?
    var period: ShowPeriod = .all
    var nearMe = false
    var sort: ShowSort = .newest
}

enum ArtistResultsEmpty: Equatable, Sendable {
    case noUpcoming, nothingNear, noPast, noneInYear, nothingNearInYear
}

// MARK: - Sections

/// Where the user is, for "Shows close to Edmonton" and "Shows in Canada".
struct HomePlace: Equatable, Sendable {
    var city: String?
    /// ISO 3166-1 alpha-2, "CA".
    var countryCode: String?
}

/// The groups an artist's shows are listed in, in order.
enum ShowArea: Hashable, CaseIterable, Sendable {
    /// `other` holds what can't be placed: the show's country, or the user's, isn't known.
    case nearby, country, international, other

    func title(home: HomePlace?, locale: Locale = .current) -> String {
        switch self {
        case .nearby: return "Shows close to \(home?.city ?? "you")"
        case .country:
            guard let code = home?.countryCode, let name = locale.localizedString(forRegionCode: code) else { return "Shows in your country" }
            return "Shows in \(Self.articled.contains(code) ? "the " : "")\(name)"
        case .international: return "International shows"
        case .other: return "More shows"
        }
    }

    private static let articled: Set<String> = ["US", "GB", "NL", "AE", "PH", "CZ", "DO"]
}

struct ArtistShowSection: Identifiable, Equatable, Sendable {
    let area: ShowArea
    let shows: [ArtistShow]
    var id: ShowArea { area }
}

// MARK: - Filters

enum ArtistResults {

    /// Matches `artist_shows`' Near me radius.
    static let nearRadiusMeters = 300_000.0
    /// `artist_shows` returns at most this many rows.
    static let rowCap = 500

    /// One row per day, the first wins (server order).
    static func deduplicated(_ shows: [ArtistShow]) -> [ArtistShow] {
        var seen = Set<ShowDay>()
        return shows.filter { seen.insert($0.day).inserted }
    }

    /// Year and Near me applied: the base every count is taken from.
    static func scoped(_ shows: [ArtistShow], year: Int?, nearMe: Bool) -> [ArtistShow] {
        shows.filter { show in
            (year == nil || show.day.year == year) && (!nearMe || (show.distanceMeters.map { $0 <= nearRadiusMeters } ?? false))
        }
    }

    static func apply(_ shows: [ArtistShow], _ filter: ArtistShowFilter) -> [ArtistShow] {
        let scoped = scoped(shows, year: filter.year, nearMe: filter.nearMe)
        let byPeriod = scoped.filter { show in
            switch filter.period {
            case .all: true
            case .upcoming: !show.isPast
            case .past: show.isPast
            }
        }
        switch filter.sort {
        case .newest: return byPeriod.sorted { $0.day > $1.day }
        case .oldest: return byPeriod.sorted { $0.day < $1.day }
        case .closest:
            // Dates without a distance come last, newest first, like every tie.
            return byPeriod.sorted { first, second in
                switch (first.distanceMeters, second.distanceMeters) {
                case let (a?, b?): a != b ? a < b : first.day > second.day
                case (_?, nil): true
                case (nil, _?): false
                case (nil, nil): first.day > second.day
                }
            }
        }
    }

    /// Close to home, then the rest of the country, then abroad. Keeps the order the shows came in; empty groups are left out.
    static func sections(_ shows: [ArtistShow], home: HomePlace?) -> [ArtistShowSection] {
        let groups = Dictionary(grouping: shows) { show -> ShowArea in
            if let distance = show.distanceMeters, distance <= nearRadiusMeters { return .nearby }
            guard let country = show.country, let mine = home?.countryCode else { return .other }
            return country == mine ? .country : .international
        }
        return ShowArea.allCases.compactMap { area in groups[area].map { ArtistShowSection(area: area, shows: $0) } }
    }

    static func counts(_ shows: [ArtistShow], year: Int?, nearMe: Bool) -> (all: Int, upcoming: Int, past: Int) {
        let scoped = scoped(shows, year: year, nearMe: nearMe)
        let past = scoped.filter(\.isPast).count
        return (scoped.count, scoped.count - past, past)
    }

    /// Distinct, newest first.
    static func years(_ shows: [ArtistShow]) -> [Int] {
        Array(Set(shows.map(\.day.year))).sorted(by: >)
    }

    /// The current year when it is the newest one with dates; the newest year when the fetch was cut at the cap;
    /// otherwise nil (All years), so an artist with next-year dates never opens on an empty Upcoming.
    static func defaultYear(years: [Int], currentYear: Int, isTruncated: Bool) -> Int? {
        guard let newest = years.first else { return nil }
        return isTruncated || newest == currentYear ? newest : nil
    }

    /// Near me and Closest need at least one distance.
    static func hasAnchor(_ shows: [ArtistShow]) -> Bool {
        shows.contains { $0.distanceMeters != nil }
    }
}

// MARK: - Copy

extension ArtistShow {

    var isLogged: Bool { myWristbandID != nil || myScore != nil }

    /// The city, else the venue.
    var title: String {
        city.flatMap { $0.isEmpty ? nil : $0 } ?? venueName
    }

    /// "Rogers Place · Thu"; just "Thu" when the title already is the venue.
    func meta(locale: Locale = .current) -> String {
        let weekday = day.weekdayAbbreviation(locale: locale)
        return title == venueName ? weekday : "\(venueName) · \(weekday)"
    }

    /// "Daniel Caesar - Son of Spergy Tour", "Daniel Caesar at Osheaga", or just the artist.
    func billing(artist: String) -> String {
        if isFestival, name.caseInsensitiveCompare(artist) != .orderedSame { return "\(artist) at \(name)" }
        if let tourName, !tourName.isEmpty { return "\(artist) - \(tourName)" }
        return artist
    }

    /// "Dev was there", "Maya + 1 friend were there", "Maya + 3 friends were there". Nil with no friends.
    var friendsText: String? {
        guard friendsThereCount > 0 else { return nil }
        let first = friendsThere.first
        let name = first?.displayName?.split(separator: " ").first.map(String.init) ?? first?.username ?? "A friend"
        guard friendsThereCount > 1 else { return "\(name) was there" }
        let others = friendsThereCount - 1
        return "\(name) + \(others) \(others == 1 ? "friend" : "friends") were there"
    }

    /// "Aug 13", or "Aug 13 · You were there" when you logged that date.
    func pinLabel(locale: Locale = .current) -> String {
        let text = day.shortText(locale: locale)
        return isLogged ? "\(text) · You were there" : text
    }

    /// "Edmonton, Daniel Caesar, Son of Spergy Tour, Rogers Place, Thursday, August 13, 2026, you rated 9, Maya + 1 friend were there".
    func accessibilityLabel(artist: String, locale: Locale = .current) -> String {
        var parts = [title, billing(artist: artist).replacingOccurrences(of: " - ", with: ", ")]
        if title != venueName { parts.append(venueName) }
        parts.append(day.spokenText(locale: locale))
        if let myScore {
            parts.append("you rated \(myScore)")
        } else if isLogged {
            parts.append("you were there")
        }
        if let friendsText { parts.append(friendsText) }
        return parts.joined(separator: ", ")
    }

    /// "Daniel Caesar, Rogers Place, Edmonton, Thursday, August 13, 2026, you were there".
    func pinAccessibilityLabel(artist: ArtistRef, locale: Locale = .current) -> String {
        var parts = [artist.name, venueName]
        if let city, !city.isEmpty { parts.append(city) }
        parts.append(day.spokenText(locale: locale))
        if isLogged { parts.append("you were there") }
        return parts.joined(separator: ", ")
    }

    /// The date as a map pin; nil without coordinates.
    func pinEvent(artist: ArtistRef) -> ExploreEvent? {
        guard let latitude, let longitude else { return nil }
        return ExploreEvent(
            id: id, name: artist.name, category: .concert, venueName: venueName, venueCity: city,
            latitude: latitude, longitude: longitude, startsAt: startsAt, thumbURL: artist.thumbURL ?? artist.imageURL
        )
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// MARK: - Camera geometry

enum ArtistResultsGeometry {

    /// Each side grows by this share of the bounds, so the outer pins aren't under the band or the panel.
    static let paddingShare = 0.25
    /// A single date (or a tight group) still frames about a city.
    static let minimumSideMeters = 10_000.0

    /// The padded bounds of the coordinates, at least `minimumSideMeters` on a side and centred. Nil when empty.
    static func fitRect(for coordinates: [CLLocationCoordinate2D]) -> MKMapRect? {
        guard !coordinates.isEmpty else { return nil }
        let bounds = coordinates.reduce(MKMapRect.null) {
            $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 0, height: 0)))
        }
        let padded = bounds.insetBy(dx: -bounds.width * paddingShare, dy: -bounds.height * paddingShare)
        let minimum = minimumSideMeters * MKMapPointsPerMeterAtLatitude(MKMapPoint(x: bounds.midX, y: bounds.midY).coordinate.latitude)
        let width = max(padded.width, minimum)
        let height = max(padded.height, minimum)
        return MKMapRect(x: padded.midX - width / 2, y: padded.midY - height / 2, width: width, height: height)
    }

    /// How many coordinates fall outside the box Explore fetches for `region`.
    static func outsideCount(_ coordinates: [CLLocationCoordinate2D], region: MKCoordinateRegion) -> Int {
        let box = ExploreBox(region: region)
        return coordinates.filter { !box.contains(latitude: $0.latitude, longitude: $0.longitude) }.count
    }
}
