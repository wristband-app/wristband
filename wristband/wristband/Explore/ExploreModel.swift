//
//  ExploreModel.swift
//  wristband
//
//  Value types for the Explore map (issue #153). Pure: no Supabase import. `ExploreEvent` is one
//  row of the `explore_events` RPC; `ExploreQuery` is what the map asks for.
//

import CoreLocation
import Foundation
import MapKit

// MARK: - Enums

enum EventCategory: String, CaseIterable, Sendable {
    case concert, festival, club, theatre, sports

    var title: String {
        switch self {
        case .concert: "Concert"
        case .festival: "Festival"
        case .club: "Club night"
        case .theatre: "Theatre"
        case .sports: "Sports"
        }
    }
}

/// A person's RSVP. Saving is separate (`ExploreEvent.isSaved`).
enum RSVPStatus: String, Sendable {
    case going, interested
}

enum ExploreSort: String, Sendable {
    case soonest, closest, friends
}

// MARK: - ExploreEvent

struct ExploreEvent: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let category: EventCategory
    let venueName: String
    var venueCity: String? = nil
    // Doubles, not CLLocationCoordinate2D: that type isn't Hashable.
    let latitude: Double
    let longitude: Double
    let startsAt: Date
    var doorsAt: Date? = nil
    var endsAt: Date? = nil
    var priceMinCents: Int? = nil
    var priceCurrency: String? = nil
    var ticketURL: URL? = nil
    var imageURL: URL? = nil
    var thumbURL: URL? = nil
    var artistName: String? = nil
    var isNew = false
    var friendsGoing: [FriendRef] = []
    var friendsGoingCount = 0
    var friendsInterestedCount = 0
    var distanceMeters: Double? = nil
    var myStatus: RSVPStatus? = nil
    var isSaved = false

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// The start time on a map pin: "8 PM", or "7:30 PM" with minutes.
    func pinTimeText(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let base = Date.FormatStyle(locale: locale, timeZone: timeZone)
        let style = calendar.component(.minute, from: startsAt) == 0 ? base.hour() : base.hour().minute()
        // Newer ICU puts a narrow no-break space before AM/PM; a plain space reads the same.
        return startsAt.formatted(style)
            .replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// VoiceOver text for a pin: "Night Fever, Friday, November 27, 8 PM, Rogers Place".
    func pinAccessibilityLabel(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let day = startsAt.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).month(.wide).day())
        return "\(name), \(day), \(pinTimeText(locale: locale, timeZone: timeZone)), \(venueName)"
    }

    /// The small image for a map pin; the full image when the source has no thumbnail.
    var pinImageURL: URL? { thumbURL ?? imageURL }

    /// Photos for the detail carousel. One for now.
    var photoURLs: [URL] { [imageURL].compactMap { $0 } }

    /// "Free", "From $79", "From $45.50". Nil without a price.
    var priceLabel: String? {
        guard let priceMinCents, let priceCurrency else { return nil }
        if priceMinCents == 0 { return "Free" }
        // English copy, so a fixed locale keeps the separators the same everywhere.
        let locale = Locale(identifier: "en_CA")
        let amount = Decimal(priceMinCents) / 100
        let fraction = priceMinCents % 100 == 0 ? 0 : 2
        if priceCurrency == "CAD" || priceCurrency == "USD" {
            return "From $" + amount.formatted(.number.locale(locale).precision(.fractionLength(fraction)))
        }
        return "From " + amount.formatted(.currency(code: priceCurrency).locale(locale).precision(.fractionLength(fraction)))
    }
}

// MARK: - ExploreQuery

struct ExploreQuery: Equatable, Sendable {
    var minLongitude: Double
    var minLatitude: Double
    var maxLongitude: Double
    var maxLatitude: Double
    var categories: Set<EventCategory> = []
    var from: Date? = nil
    var to: Date? = nil
    var text = ""
    var sort: ExploreSort = .soonest
    var userLatitude: Double? = nil
    var userLongitude: Double? = nil
    var limit = 100
}

// MARK: - ExploreBox

/// A map region rounded outward to 0.01 degrees. It is both the query box and the cache key, so
/// nearby camera positions share one fetch. Stored as whole hundredths so hashing is exact.
struct ExploreBox: Hashable, Sendable {
    private static let hundredths = 100.0

    private let minLatitudeHundredths: Int
    private let minLongitudeHundredths: Int
    private let maxLatitudeHundredths: Int
    private let maxLongitudeHundredths: Int

    init(region: MKCoordinateRegion) {
        let halfLatitude = region.span.latitudeDelta / 2
        let halfLongitude = region.span.longitudeDelta / 2
        minLatitudeHundredths = Self.clamped(Self.scaled(region.center.latitude - halfLatitude).rounded(.down), 90)
        maxLatitudeHundredths = Self.clamped(Self.scaled(region.center.latitude + halfLatitude).rounded(.up), 90)
        minLongitudeHundredths = Self.clamped(Self.scaled(region.center.longitude - halfLongitude).rounded(.down), 180)
        maxLongitudeHundredths = Self.clamped(Self.scaled(region.center.longitude + halfLongitude).rounded(.up), 180)
    }

    var minLatitude: Double { Double(minLatitudeHundredths) / Self.hundredths }
    var minLongitude: Double { Double(minLongitudeHundredths) / Self.hundredths }
    var maxLatitude: Double { Double(maxLatitudeHundredths) / Self.hundredths }
    var maxLongitude: Double { Double(maxLongitudeHundredths) / Self.hundredths }

    var query: ExploreQuery {
        ExploreQuery(minLongitude: minLongitude, minLatitude: minLatitude, maxLongitude: maxLongitude, maxLatitude: maxLatitude)
    }

    /// Hundredths of a degree; the 1e-6 rounding absorbs binary noise (53.5 * 100 = 5350.000000000001).
    private static func scaled(_ degrees: Double) -> Double {
        (degrees * hundredths * 1e6).rounded() / 1e6
    }

    private static func clamped(_ value: Double, _ limitDegrees: Double) -> Int {
        Int(min(max(value, -limitDegrees * hundredths), limitDegrees * hundredths))
    }
}

#if DEBUG
// MARK: - Fixtures

/// The eight Edmonton seed events (`supabase/seed.sql`) for previews and tests.
enum ExploreFixtures {

    /// A fixed instant; each event's day is counted from Edmonton midnight of this date, so previews don't drift.
    static let reference = Date(timeIntervalSince1970: 1_795_000_000)

    private static func start(day: Int, hour: Int, minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Edmonton") ?? .current
        let midnight = calendar.startOfDay(for: reference)
        let date = calendar.date(byAdding: .day, value: day, to: midnight) ?? midnight
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
    }

    private static func event(
        _ name: String, _ venue: String, _ category: EventCategory, _ latitude: Double, _ longitude: Double,
        day: Int, hour: Int, minute: Int = 0, cents: Int, thumbURL: URL? = nil
    ) -> ExploreEvent {
        ExploreEvent(
            id: UUID(), name: name, category: category, venueName: venue, venueCity: "Edmonton",
            latitude: latitude, longitude: longitude, startsAt: start(day: day, hour: hour, minute: minute),
            priceMinCents: cents, priceCurrency: "CAD", thumbURL: thumbURL
        )
    }

    static let nightFever = event("Night Fever", "Rogers Place", .concert, 53.5469, -113.4979, day: 2, hour: 20, cents: 7900)

    static let events: [ExploreEvent] = [
        nightFever,
        event("Juniper Static", "The Starlite Room", .club, 53.5437, -113.4936, day: 3, hour: 21, cents: 2500),
        event("Winter Light Fest", "Borden Park", .festival, 53.5713, -113.4626, day: 9, hour: 17, cents: 4500),
        event("Glass Coast", "Midway", .concert, 53.4985, -113.4970, day: 10, hour: 20, cents: 3800),
        event("Field Notes", "Winspear Centre", .theatre, 53.5442, -113.4879, day: 1, hour: 19, minute: 30, cents: 4200),
        event("Afterglow", "Union Hall", .club, 53.4995, -113.5135, day: 2, hour: 22, cents: 2000),
        event("Folk Fest Social", "Gallagher Park", .festival, 53.5329, -113.4676, day: 18, hour: 14, cents: 0),
        event("Oilers vs Flames", "Rogers Place", .sports, 53.5469, -113.4979, day: 3, hour: 19, cents: 9500),
    ]
}
#endif
