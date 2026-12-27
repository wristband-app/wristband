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
    func searchArtists(_ query: String, limit: Int) async throws -> [ArtistSuggestion]
    func loadFeaturedArtists(limit: Int) async throws -> [ArtistSuggestion]
}

extension FavouriteArtistsStoring {
    func searchArtists(_ query: String, limit: Int) async throws -> [ArtistSuggestion] {
        try await searchNames(query, limit: limit).map { ArtistSuggestion(name: $0) }
    }

    func loadFeaturedArtists(limit: Int) async throws -> [ArtistSuggestion] {
        []
    }
}

struct SupabaseFavouriteArtistsStore: FavouriteArtistsStoring {

    let client: SupabaseClient?

    private struct NameRow: Decodable { let artist_name: String }
    /// `artist_name` is null for festivals and imports without one; the show name stands in then (DF-1).
    struct EventArtistRow: Decodable {
        let artist_name: String?
        let name: String
    }
    private struct SuggestArtistRow: Decodable {
        let title: String
        let image_url: String?
        let thumb_url: String?
    }
    private struct FeaturedArtistRow: Decodable {
        let name: String
        let image_url: String?
        let thumb_url: String?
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
        try await searchArtists(query, limit: limit).map(\.name)
    }

    /// Uses the indexed `search_suggest` RPC (`kinds: ["artist"]`) on `public.artists` instead of
    /// scanning `public.events`, returning popularity-ranked matches with their photo URLs.
    func searchArtists(_ query: String, limit: Int) async throws -> [ArtistSuggestion] {
        let client = try requireClient()
        let params = SearchSuggestRPCParams(SearchSuggestQuery(
            text: query,
            limit: min(max(limit, 1), SearchConstants.expandedLimit),
            kinds: [.artist]
        ))
        let rows: [SuggestArtistRow] = try await client
            .rpc("search_suggest", params: params)
            .execute().value
        return ArtistCatalog.distinctValidSuggestions(rows.map {
            ArtistSuggestion(
                name: $0.title,
                imageURL: Self.httpsURL($0.image_url),
                thumbURL: Self.httpsURL($0.thumb_url)
            )
        }, limit: limit)
    }

    /// Loads real popular/on-tour artists with photos from `suggested_artists`.
    func loadFeaturedArtists(limit: Int) async throws -> [ArtistSuggestion] {
        let client = try requireClient()
        let params = SuggestedArtistsRPCParams(
            limit: min(max(limit, 1), SearchConstants.expandedLimit),
            nearLatitude: nil,
            nearLongitude: nil
        )
        let rows: [FeaturedArtistRow] = try await client
            .rpc("suggested_artists", params: params)
            .execute().value
        return ArtistCatalog.distinctValidSuggestions(rows.map {
            ArtistSuggestion(
                name: $0.name,
                imageURL: Self.httpsURL($0.image_url),
                thumbURL: Self.httpsURL($0.thumb_url)
            )
        }, limit: limit)
    }

    private static func httpsURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), url.scheme?.lowercased() == "https" else { return nil }
        return url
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
