//
//  ExploreModel.swift
//  wristband
//
//  Value types for the Explore map (issue #153). Pure: no Supabase import. `ExploreEvent` is one
//  row of the `explore_events` RPC; `ExploreQuery` is what the map asks for.
//

import CoreLocation
import Foundation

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
