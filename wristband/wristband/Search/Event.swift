//
//  Event.swift
//  wristband
//
//  Plain value type for a public.events row (F2-01).
//  Pure data; no view logic; no Supabase SDK import.
//  Uses CodingKeys to map snake_case Postgres columns to camelCase Swift properties.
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

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case venueName  = "venue_name"
        case venueCity  = "venue_city"
        case startsAt   = "starts_at"
        case year
        case source
        case sourceId   = "source_id"
        case sourceURL  = "source_url"
    }
}
