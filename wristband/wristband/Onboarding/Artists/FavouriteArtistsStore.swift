//
//  FavouriteArtistsStore.swift
//  wristband
//
//  F9-03b: reads and writes the caller's favourite_artists rows, and suggests artists from events (artist_name, falling back to name).
//

import Foundation
import Supabase

enum FavouriteArtistsStoreError: Error {
    case notConfigured
    /// The table is not in the hosted schema yet (PGRST205 / 42P01).
    case unavailable
}

protocol FavouriteArtistsStoring: Sendable {
    func load(userID: UUID) async throws -> [String]
    /// Deletes `remove`, then inserts `add`. Both halves are idempotent.
    func save(userID: UUID, add: [String], remove: [String]) async throws
    func searchNames(_ query: String, limit: Int) async throws -> [String]
}

struct SupabaseFavouriteArtistsStore: FavouriteArtistsStoring {

    let client: SupabaseClient?

    private struct NameRow: Decodable { let artist_name: String }
    /// `artist_name` is null for festivals and imports without one; the show name stands in then (DF-1).
    struct EventArtistRow: Decodable {
        let artist_name: String?
        let name: String
    }
    private struct NewRow: Encodable { let user_id: String; let artist_name: String }

    func load(userID: UUID) async throws -> [String] {
        let client = try requireClient()
        do {
            let rows: [NameRow] = try await client.from("favourite_artists")
                .select("artist_name")
                .eq("user_id", value: userID.uuidString.lowercased())
                .execute().value
            return rows.map(\.artist_name)
        } catch { throw Self.mapped(error) }
    }

    func save(userID: UUID, add: [String], remove: [String]) async throws {
        let client = try requireClient()
        let id = userID.uuidString.lowercased()
        do {
            for name in remove {
                try await client.from("favourite_artists").delete()
                    .eq("user_id", value: id).eq("artist_name", value: name).execute()
            }
            guard !add.isEmpty else { return }
            try await client.from("favourite_artists")
                .upsert(add.map { NewRow(user_id: id, artist_name: $0) },
                        onConflict: "user_id,artist_name", ignoreDuplicates: true)
                .execute()
        } catch { throw Self.mapped(error) }
    }

    func searchNames(_ query: String, limit: Int) async throws -> [String] {
        let client = try requireClient()
        let pattern = "%\(query)%"
        // `query` is already stripped of PostgREST filter syntax (ArtistCatalog.sanitisedQuery).
        let rows: [EventArtistRow] = try await client.from("events")
            .select("artist_name,name")
            .or("artist_name.ilike.\(pattern),and(artist_name.is.null,name.ilike.\(pattern))")
            .order("starts_at", ascending: false, nullsFirst: true) // Match events_starts_at_idx (DESC NULLS FIRST).
            .limit(limit)
            .execute().value
        return Self.distinctSuggestions(rows)
    }

    /// Artist name, or the show name when there is none. Duplicates dropped, order kept.
    static func distinctSuggestions(_ rows: [EventArtistRow]) -> [String] {
        var seen = Set<String>()
        return rows.map { $0.artist_name ?? $0.name }.filter { seen.insert($0).inserted }
    }

    private func requireClient() throws -> SupabaseClient {
        guard let client else { throw FavouriteArtistsStoreError.notConfigured }
        return client
    }

    private static func mapped(_ error: Error) -> Error {
        if let postgrest = error as? PostgrestError, ["PGRST205", "42P01"].contains(postgrest.code) {
            return FavouriteArtistsStoreError.unavailable
        }
        return error
    }
}
