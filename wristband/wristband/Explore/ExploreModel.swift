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

    /// The type filters, in order. Theatre and Sports have none; they show when no type is selected.
    static let typeFilters: [EventCategory] = [.concert, .festival, .club]

    /// The plural in the type filter: "Concerts", "Festivals", "Club nights".
    var pluralTitle: String {
        switch self {
        case .concert: "Concerts"
        case .festival: "Festivals"
        case .club: "Club nights"
        case .theatre: "Theatre"
        case .sports: "Sports"
        }
    }
}

/// A person's RSVP. Saving is separate (`ExploreEvent.isSaved`).
enum RSVPStatus: String, Sendable {
    case going, interested
}

enum ExploreSort: String, CaseIterable, Sendable {
    case soonest, closest, friends

    var title: String {
        switch self {
        case .soonest: "Soonest"
        case .closest: "Closest"
        case .friends: "Most friends"
        }
    }
}

// MARK: - ExploreLocationAccess

/// Whether the app may read the user's location, as Explore cares about it.
enum ExploreLocationAccess: Equatable, Sendable {
    case allowed, notDetermined, denied

    /// Restricted and denied (also reported when Location Services is off system-wide) are both `.denied`.
    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: self = .allowed
        case .notDetermined: self = .notDetermined
        case .denied, .restricted: self = .denied
        @unknown default: self = .denied
        }
    }
}

// MARK: - ExploreStack

/// The events at one spot that zooming can't separate, listed in the panel.
struct ExploreStack: Equatable, Sendable {
    /// In start order.
    let eventIDs: [UUID]
    let title: String
}

// MARK: - ExploreFilters

struct ExploreFilters: Hashable, Sendable {
    var categories: Set<EventCategory> = []
    /// The chosen days; nil is Any date.
    var dates: ExploreDateRange?
    var sort: ExploreSort = .soonest
    /// Only events priced at $0. Lives in the Type menu.
    var freeOnly = false

    /// What the selection haptic watches: the types, the dates and Free, not the sort.
    struct FilterSelection: Hashable { let categories: Set<EventCategory>; let dates: ExploreDateRange?; let freeOnly: Bool }
    var filterSelection: FilterSelection { FilterSelection(categories: categories, dates: dates, freeOnly: freeOnly) }

    /// "All", or the chosen plural titles in the fixed order ("Concerts, Club nights"), with " · Free" when Free is on.
    var typeLabel: String {
        let titles = EventCategory.typeFilters.filter(categories.contains).map(\.pluralTitle)
        let types = titles.isEmpty ? nil : titles.joined(separator: ", ")
        switch (types, freeOnly) {
        case (nil, false): return "All"
        case (nil, true): return "Free"
        case (let types?, false): return types
        case (let types?, true): return "\(types) · Free"
        }
    }
}

/// The cache key: the fetched box and the filters (types, dates and sort) it was fetched with.
struct ExploreFetchKey: Hashable, Sendable {
    let box: ExploreBox
    let filters: ExploreFilters
}

// MARK: - PhotoCredit

/// The credit for an artist photo from Wikimedia Commons: "Raph_PH · CC BY 2.0".
struct PhotoCredit: Hashable, Sendable {
    let text: String
    /// The photo's Commons file page, when the server sent a valid one.
    var pageURL: URL? = nil

    /// "Photo: Raph_PH · CC BY 2.0".
    var captionText: String { "Photo: \(text)" }

    /// "Photo by Raph_PH, CC BY 2.0".
    var accessibilityLabel: String { "Photo by " + text.replacingOccurrences(of: " · ", with: ", ") }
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
    /// Who took the photo and under which licence; nil when the image carries no credit.
    var photoCredit: PhotoCredit? = nil

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Whether the show is over: it ended, or started more than four hours ago with no listed end (the
    /// same line the server uses for "upcoming"). Past shows have no tickets, RSVP or calendar entry.
    func isPast(now: Date = Date()) -> Bool {
        (endsAt ?? startsAt.addingTimeInterval(Self.assumedDuration)) <= now
    }

    private static let assumedDuration: TimeInterval = 4 * 60 * 60

    /// The start time on a map pin: "8 PM", or "7:30 PM" with minutes.
    func pinTimeText(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        Self.timeText(startsAt, locale: locale, timeZone: timeZone)
    }

    /// "8 PM" or "7:30 PM" with minutes, in `timeZone`.
    private static func timeText(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let base = Date.FormatStyle(locale: locale, timeZone: timeZone)
        let style = calendar.component(.minute, from: date) == 0 ? base.hour() : base.hour().minute()
        // Newer ICU puts a narrow no-break space before AM/PM; a plain space reads the same.
        return date.formatted(style)
            .replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// VoiceOver text for a pin: "Night Fever, Friday, November 27, 8 PM, Rogers Place".
    func pinAccessibilityLabel(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let day = startsAt.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).month(.wide).day())
        return "\(name), \(day), \(pinTimeText(locale: locale, timeZone: timeZone)), \(venueName)"
    }

    /// The small image for a map pin; the full image when the source has no thumbnail.
    var pinImageURL: URL? { thumbURL ?? imageURL }

    var posterImageURL: URL? { imageURL ?? thumbURL }

    func alternateImageURL(after failed: URL) -> URL? {
        guard imageURL != thumbURL else { return nil }
        if failed == imageURL { return thumbURL }
        if failed == thumbURL { return imageURL }
        return nil
    }

    /// Two sizes of the same photo count as one carousel item.
    var photoURLs: [URL] { [posterImageURL].compactMap { $0 } }

    // MARK: Card text

    private func calendarFormat(_ locale: Locale, _ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, timeZone: timeZone)
    }

    /// "1.2 km" in the locale's road units. Nil without a distance.
    func distanceText(locale: Locale = .current, spoken: Bool = false) -> String? {
        guard let distanceMeters else { return nil }
        return Measurement(value: distanceMeters, unit: UnitLength.meters).formatted(
            .measurement(
                width: spoken ? .wide : .abbreviated, usage: .road,
                numberFormatStyle: .number.precision(.fractionLength(0...1))
            ).locale(locale)
        )
    }

    /// "Concert · Fri, Nov 27 · 8 PM"; a past show carries its year.
    func cardWhenText(locale: Locale = .current, timeZone: TimeZone = .current, now: Date = Date()) -> String {
        let style = calendarFormat(locale, timeZone).weekday(.abbreviated).month(.abbreviated).day()
        let day = startsAt.formatted(isPast(now: now) ? style.year() : style)
        return "\(category.title) · \(day) · \(pinTimeText(locale: locale, timeZone: timeZone))"
    }

    /// The full-search row subtitle: "Edmonton · Fri, Nov 27". The venue stands in when there is no city.
    /// A past show leads with "Past" (text, not colour) and carries its year: "Past · Edmonton · Nov 27, 2019".
    func suggestionSubtitle(locale: Locale = .current, timeZone: TimeZone = .current, now: Date = Date()) -> String {
        let past = isPast(now: now)
        // Past: no weekday, so the year fits on one line.
        let style = calendarFormat(locale, timeZone).month(.abbreviated).day()
        let day = startsAt.formatted(past ? style.year() : calendarFormat(locale, timeZone).weekday(.abbreviated).month(.abbreviated).day())
        return (past ? "Past · " : "") + "\(venueCity ?? venueName) · \(day)"
    }

    /// "NOV" on the card's date chip.
    func dateChipMonth(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        startsAt.formatted(calendarFormat(locale, timeZone).month(.abbreviated)).uppercased(with: locale)
    }

    /// "27" on the card's date chip.
    func dateChipDay(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        startsAt.formatted(calendarFormat(locale, timeZone).day())
    }

    /// "Maya is going", "Maya + 1 friend going", "3 friends going". Nil when no friend goes.
    var friendsGoingText: String? {
        guard friendsGoingCount > 0 else { return nil }
        let first = friendsGoing.first.flatMap { friend in
            (friend.displayName?.split(separator: " ").first).map(String.init) ?? friend.username
        }
        guard let first, !first.isEmpty else {
            return "\(friendsGoingCount) \(friendsGoingCount == 1 ? "friend" : "friends") going"
        }
        switch friendsGoingCount {
        case 1: return "\(first) is going"
        case 2: return "\(first) + 1 friend going"
        default: return "\(first) + \(friendsGoingCount - 1) friends going"
        }
    }

    /// One VoiceOver sentence for a card.
    func cardAccessibilityLabel(locale: Locale = .current, timeZone: TimeZone = .current, now: Date = Date()) -> String {
        let past = isPast(now: now)
        let wide = calendarFormat(locale, timeZone).weekday(.wide).month(.wide).day()
        let day = startsAt.formatted(past ? wide.year() : wide)
        var parts = [name, venueName]
        if let distance = distanceText(locale: locale, spoken: true) { parts.append(distance) }
        parts += [category.title, day, pinTimeText(locale: locale, timeZone: timeZone)]
        if let friends = friendsGoingText { parts.append(friends.replacingOccurrences(of: " + ", with: " and ")) }
        if !past, let priceLabel { parts.append(priceLabel) }
        return parts.joined(separator: ", ")
    }

    // MARK: Detail text

    /// "Concert · Rogers Place".
    var detailSubtitle: String { "\(category.title) · \(venueName)" }

    /// "7 PM" for the doors time, "—" when it isn't listed.
    func doorsText(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        doorsAt.map { Self.timeText($0, locale: locale, timeZone: timeZone) } ?? "—"
    }

    func doorsAccessibilityText(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        doorsAt == nil ? "Doors, not listed" : "Doors, \(doorsText(locale: locale, timeZone: timeZone))"
    }

    /// "NOV 27" in the stats row; a past show adds its year: "NOV 27 2019".
    func dateStatText(locale: Locale = .current, timeZone: TimeZone = .current, now: Date = Date()) -> String {
        let text = "\(dateChipMonth(locale: locale, timeZone: timeZone)) \(dateChipDay(locale: locale, timeZone: timeZone))"
        return isPast(now: now) ? text + " " + startsAt.formatted(calendarFormat(locale, timeZone).year()) : text
    }

    /// "Date, November 27" ("Date, November 27, 2019" for a past show).
    func dateStatAccessibilityText(locale: Locale = .current, timeZone: TimeZone = .current, now: Date = Date()) -> String {
        let style = calendarFormat(locale, timeZone).month(.wide).day()
        return "Date, " + startsAt.formatted(isPast(now: now) ? style.year() : style)
    }

    /// The TICKETS stat: "Free", "$79", "See tickets" (link only) or "—".
    var ticketsStatText: String {
        if let priceLabel { return priceLabel.hasPrefix("From ") ? String(priceLabel.dropFirst("From ".count)) : priceLabel }
        return ticketURL == nil ? "—" : "See tickets"
    }

    /// The tickets row title: the price, or "Tickets".
    var ticketsRowTitle: String { priceLabel ?? "Tickets" }

    /// "1.2 km away", else the city, else nil.
    func venueDetailText(locale: Locale = .current, spoken: Bool = false) -> String? {
        if let distance = distanceText(locale: locale, spoken: spoken) { return "\(distance) away" }
        return venueCity
    }

    /// "Rogers Place, Edmonton" for the calendar.
    var calendarLocation: String { [venueName, venueCity].compactMap { $0 }.joined(separator: ", ") }

    /// The listed end, or three hours after the start.
    var calendarEndDate: Date { endsAt ?? startsAt.addingTimeInterval(3 * 60 * 60) }

    /// The venue as a Maps item (built on the main actor; `MKMapItem` isn't Sendable).
    @MainActor
    var mapItem: MKMapItem {
        let item = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
        item.name = venueName
        return item
    }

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
    var sort: ExploreSort = .soonest
    var freeOnly = false
    var userLatitude: Double? = nil
    var userLongitude: Double? = nil
    var limit = ExploreQuery.defaultLimit

    static let defaultLimit = 100
}

// MARK: - ExploreSearchQuery

/// The full search's request: events from anywhere (upcoming first, then past) matching `text`, nearest to
/// the origin first. The origin is rounded to 0.01 degrees (as `ExploreBox` is), so the key is exact.
struct ExploreSearchQuery: Hashable, Sendable {
    /// Three: trigram indexes cannot serve shorter patterns, so a 2-character rare term would scan the table.
    static let minimumLength = 3
    static let defaultLimit = 5

    let text: String
    let categories: Set<EventCategory>
    let from: Date?
    let to: Date?
    let nearLatitude: Double?
    let nearLongitude: Double?
    let limit: Int

    init(text: String, filters: ExploreFilters, window: (from: Date, to: Date)?, near: CLLocationCoordinate2D?, limit: Int = defaultLimit) {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        categories = filters.categories
        from = window?.from
        to = window?.to
        nearLatitude = near.map { Self.rounded($0.latitude) }
        nearLongitude = near.map { Self.rounded($0.longitude) }
        self.limit = limit
    }

    /// Same scaled rounding as `ExploreBox`: the 1e-6 step absorbs binary noise.
    private static func rounded(_ degrees: Double) -> Double {
        ((degrees * 100 * 1e6).rounded() / 1e6).rounded() / 100
    }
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

    func contains(latitude: Double, longitude: Double) -> Bool {
        (minLatitude...maxLatitude).contains(latitude) && (minLongitude...maxLongitude).contains(longitude)
    }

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

    static let nightFever: ExploreEvent = {
        var built = event("Night Fever", "Rogers Place", .concert, 53.5469, -113.4979, day: 2, hour: 20, cents: 7900)
        built.friendsGoing = [
            FriendRef(id: UUID(), displayName: "Maya Chen", username: "maya"),
            FriendRef(id: UUID(), displayName: "Dev Patel", username: "dev"),
            FriendRef(id: UUID(), displayName: "Sam Ortiz", username: "sam"),
        ]
        built.friendsGoingCount = 3
        built.distanceMeters = 1200
        built.doorsAt = start(day: 2, hour: 19)
        built.ticketURL = URL(string: "https://www.ticketmaster.ca/")
        return built
    }()

    private static let juniperStatic: ExploreEvent = {
        var built = event("Juniper Static", "The Starlite Room", .club, 53.5437, -113.4936, day: 3, hour: 21, cents: 2500)
        built.isSaved = true
        built.distanceMeters = 2300
        return built
    }()

    private static let winterLightFest: ExploreEvent = {
        var built = event("Winter Light Fest", "Borden Park", .festival, 53.5713, -113.4626, day: 9, hour: 17, cents: 4500)
        built.myStatus = .interested
        built.friendsGoing = [FriendRef(id: UUID(), displayName: "Maya Chen", username: "maya")]
        built.friendsGoingCount = 1
        built.distanceMeters = 4800
        return built
    }()

    private static let glassCoast: ExploreEvent = {
        var built = event("Glass Coast", "Midway", .concert, 53.4985, -113.4970, day: 10, hour: 20, cents: 3800)
        built.priceMinCents = nil
        built.priceCurrency = nil
        return built
    }()

    /// Night Fever with an artist photo from Wikimedia Commons and its credit.
    static let creditedPhoto: ExploreEvent = {
        var built = nightFever
        built.imageURL = URL(string: "https://upload.wikimedia.org/wikipedia/commons/a/ab/Raph_PH.jpg")
        built.photoCredit = PhotoCredit(
            text: "Raph_PH · CC BY 2.0", pageURL: URL(string: "https://commons.wikimedia.org/wiki/File:Raph_PH.jpg")
        )
        return built
    }()

    /// A show well before `reference`, like a setlist.fm one: no image, price or doors.
    static let pastShow: ExploreEvent = {
        var built = event("Glass Coast", "Midway", .concert, 53.4985, -113.4970, day: -400, hour: 20, cents: 0)
        built.priceMinCents = nil
        built.priceCurrency = nil
        return built
    }()

    static let events: [ExploreEvent] = [
        nightFever,
        juniperStatic,
        winterLightFest,
        glassCoast,
        event("Field Notes", "Winspear Centre", .theatre, 53.5442, -113.4879, day: 1, hour: 19, minute: 30, cents: 4200),
        event("Afterglow", "Union Hall", .club, 53.4995, -113.5135, day: 2, hour: 22, cents: 2000),
        event("Folk Fest Social", "Gallagher Park", .festival, 53.5329, -113.4676, day: 18, hour: 14, cents: 0),
        event("Oilers vs Flames", "Rogers Place", .sports, 53.5469, -113.4979, day: 3, hour: 19, cents: 9500),
    ]
}
#endif
