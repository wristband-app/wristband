//
//  Event.swift
//  wristband
//
//  Plain value type for a public.events row (F2-01).
//  Pure data; no view logic; no Supabase SDK import.
//  Uses CodingKeys to map snake_case Postgres columns to camelCase Swift properties.
//  DF-1: optional artist_name and tour_name; selectColumns is the one column list for every events read.
//  `year` is read directly from the generated column; it is not recomputed client-side.
//

import Foundation

/// A live-event row from `public.events`. Value type; pure data; no view logic.
nonisolated struct Event: Decodable, Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let venueName: String
    let venueCity: String?
    let startsAt: Date
    let year: Int
    let source: String
    let sourceId: String
    /// The show's page at its source (Ticketmaster / MusicBrainz). Nil for seed rows and for
    /// queries that don't select it.
    var sourceURL: URL? = nil
    // DF-1. `var` with a nil default keeps every memberwise call site compiling and still lets the
    // synthesized Decodable use decodeIfPresent (a `let` with a default would be skipped by decoding,
    // and an extension init would clash with the memberwise one). Absent or null keys decode to nil.
    var artistName: String? = nil
    var tourName: String? = nil

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case name
        case venueName  = "venue_name"
        case venueCity  = "venue_city"
        case startsAt   = "starts_at"
        case year
        case source
        case sourceId   = "source_id"
        case sourceURL  = "source_url"
        case artistName = "artist_name"
        case tourName   = "tour_name"
    }

    /// PostgREST column list for every events read (top-level and embedded `event:events(...)`).
    static let selectColumns = CodingKeys.allCases.map(\.rawValue).joined(separator: ",")

    /// Placeholder event for redacted loading skeletons.
    static func placeholder(
        id: UUID = UUID(),
        name: String = "Event Name Placeholder",
        venueName: String = "Venue Name",
        startsAt: Date = Date(timeIntervalSince1970: 1_743_811_200),
        year: Int = 2026,
        source: String = "stub"
    ) -> Event {
        Event(
            id: id,
            name: name,
            venueName: venueName,
            venueCity: nil,
            startsAt: startsAt,
            year: year,
            source: source,
            sourceId: "placeholder"
        )
    }
}
