//
//  SearchRepository.swift
//  wristband
//
//  Protocol seam for map search (F-SEARCH slice 1, issue #177). `SupabaseSearchRepository` calls the
//  `search_suggest`, `suggested_artists`, `artist_shows` and `follow_artist` RPCs from
//  `supabase/migrations/20261203120100_search_rpcs.sql`; inject a stub in tests.
//
//  Only this file imports the Supabase SDK within the Search folder.
//

import Foundation
import Supabase

// One formatter per format, not one per call. ISO8601DateFormatter is thread-safe but isn't marked
// Sendable in the Xcode 26.4 SDK CI uses, hence `(unsafe)`.
private nonisolated(unsafe) let iso8601: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
}()

private nonisolated(unsafe) let iso8601Fractional: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
}()

// MARK: - Protocol

protocol SearchRepository: Sendable {
    /// Mixed artist, show and venue matches for the typed text.
    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit]
    /// Maya loves, Near you and On tour artists, best reason first.
    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist]
    func artistPhoto(id: UUID) async throws -> ArtistPhoto?
    func artistGenres(artistID: UUID) async throws -> [String]
    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow]
    /// One row per date for the artist.
    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow]
    /// Idempotent; returns the new state. Callers update optimistically and roll back on throw.
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool
    /// The whole event row, for opening a show from an `artist_shows` row (which has no source columns).
    func event(id: UUID) async throws -> Event
}

/// Thrown when there is no Supabase client.
enum SearchRepositoryError: Error, Equatable {
    case notConfigured
}

// MARK: - Supabase implementation

protocol EventArtistClient: Sendable {
    func artist(named name: String) async throws -> ArtistRef
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool
}

struct SupabaseSearchRepository: SearchRepository, EventArtistClient {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    /// The repository the app uses.
    static var live: SupabaseSearchRepository {
        SupabaseSearchRepository(client: SupabaseClientProvider.shared)
    }

    func artist(named name: String) async throws -> ArtistRef {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw SearchRepositoryError.notConfigured
        }
        nonisolated struct Row: Decodable {
            let id: UUID
            let name: String
        }
        nonisolated struct Pick: Decodable { let artist_name: String }
        let key = name.lowercased()
        let row: Row = try await client.from("artists")
            .select("id,name")
            .eq("name_key", value: key)
            .single().execute().value
        let picks: [Pick] = try await client.from("favourite_artists")
            .select("artist_name")
            .eq("user_id", value: userID.uuidString)
            .ilike("artist_name", pattern: name.escapedForLike)
            .execute().value
        return ArtistRef(id: row.id, name: row.name, isFollowing: picks.contains { $0.artist_name.lowercased() == key })
    }

    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit] {
        guard let client else { throw SearchRepositoryError.notConfigured }
        if LocalGuestReads.isActive(client) {
            return try await GuestSearchReads.suggest(client: client, query: query)
        }
        let data = try await client.rpc("search_suggest", params: SearchSuggestRPCParams(query)).execute().data
        return try SearchRPCDecoding.decodeHits(data)
    }

    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist] {
        guard let client else { throw SearchRepositoryError.notConfigured }
        if LocalGuestReads.isActive(client) { return [] }
        let params = SuggestedArtistsRPCParams(limit: limit, nearLatitude: nearLatitude, nearLongitude: nearLongitude)
        let data = try await client.rpc("suggested_artists", params: params).execute().data
        return try SearchRPCDecoding.decodeSuggestedArtists(data)
    }

    func artistPhoto(id: UUID) async throws -> ArtistPhoto? {
        if LocalGuestReads.isActive(client) { return nil }
        guard let client else { throw SearchRepositoryError.notConfigured }
        let data = try await client.from("artists")
            .select("image_url,thumb_url,image_credit,image_credit_url")
            .eq("id", value: id.uuidString).single().execute().data
        return try SearchRPCDecoding.decodeArtistPhoto(data)
    }

    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow] {
        if LocalGuestReads.isActive(client) { return [] }
        guard let client else { throw SearchRepositoryError.notConfigured }
        let data = try await client.rpc("similar_shows", params: query).execute().data
        return try SearchRPCDecoding.decodeSimilarShows(data)
    }

    func artistGenres(artistID: UUID) async throws -> [String] {
        if LocalGuestReads.isActive(client) { return [] }
        guard let client else { throw SearchRepositoryError.notConfigured }
        let row: GenreRow = try await client.from("artists")
            .select("genres").eq("id", value: artistID.uuidString).single().execute().value
        return row.genres
    }

    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] {
        if LocalGuestReads.isActive(client) { return [] }
        guard let client else { throw SearchRepositoryError.notConfigured }
        let data = try await client.rpc("artist_shows", params: ArtistShowsRPCParams(query)).execute().data
        return try SearchRPCDecoding.decodeArtistShows(data)
    }

    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool {
        guard let client else { throw SearchRepositoryError.notConfigured }
        let state: Bool = try await client
            .rpc("follow_artist", params: FollowArtistRPCParams(artist: artistID, follow: following))
            .execute()
            .value
        return state
    }

    func event(id: UUID) async throws -> Event {
        guard let client else { throw SearchRepositoryError.notConfigured }
        return try await client.from("events").select(Event.selectColumns).eq("id", value: id.uuidString).single().execute().value
    }
}

// MARK: - Local guest public search

/// Typeahead over `public.events` when Continue as guest has no session.
enum GuestSearchReads {
    private struct Row: Decodable {
        let id: UUID
        let name: String
        let venueName: String
        let venueCity: String?
        let venueLat: Double?
        let venueLng: Double?
        let startsAt: Date
        let artistName: String?
        let thumbUrl: String?
        let imageUrl: String?
    }

    static func suggest(client: SupabaseClient, query: SearchSuggestQuery) async throws -> [SearchHit] {
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = "%" + text.escapedForLike + "%"
        let data = try await client.from("events")
            .select("id,name,venue_name,venue_city,venue_lat,venue_lng,starts_at,artist_name,thumb_url,image_url")
            .or("name.ilike.\(pattern),venue_name.ilike.\(pattern),artist_name.ilike.\(pattern),venue_city.ilike.\(pattern)")
            .order("starts_at", ascending: true)
            .limit(min(max(query.limit, 1), 20))
            .execute()
            .data
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            guard let date = fractional.date(from: string) ?? plain.date(from: string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode date string: \(string)")
            }
            return date
        }
        let rows = try decoder.decode([Row].self, from: data)
        let kinds = query.kinds
        var hits: [SearchHit] = []
        var seenVenues = Set<String>()
        for row in rows {
            if kinds.isEmpty || kinds.contains(.show) {
                let city = row.venueCity ?? ""
                let title = city.isEmpty ? row.name : "\(row.artistName ?? row.name) · \(city)"
                hits.append(SearchHit(
                    id: "show:\(row.id.uuidString.lowercased())",
                    kind: .show,
                    entityID: row.id,
                    title: title,
                    meta: row.venueName,
                    imageURL: httpsURL(row.thumbUrl) ?? httpsURL(row.imageUrl),
                    startsAt: row.startsAt,
                    venueName: row.venueName,
                    city: row.venueCity,
                    latitude: row.venueLat,
                    longitude: row.venueLng
                ))
            }
            if kinds.isEmpty || kinds.contains(.venue) {
                let key = "\(row.venueName.lowercased())|\((row.venueCity ?? "").lowercased())"
                if seenVenues.insert(key).inserted {
                    hits.append(SearchHit(
                        id: "venue:\(key)",
                        kind: .venue,
                        title: row.venueName,
                        meta: row.venueCity.map { "Venue · \($0)" } ?? "Venue",
                        city: row.venueCity,
                        latitude: row.venueLat,
                        longitude: row.venueLng
                    ))
                }
            }
        }
        return Array(hits.prefix(min(max(query.limit, 1), 20)))
    }

    private static func httpsURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), url.scheme == "https" else { return nil }
        return url
    }
}

// MARK: - RPC params

private func clampedLimit(_ limit: Int) -> Int { min(max(limit, 1), 20) }

/// Keys match the SQL argument names of `search_suggest`. Nil optionals are left out so the SQL
/// defaults apply.
struct SearchSuggestRPCParams: Encodable, Equatable {
    let q: String
    let lim: Int
    let kinds: [String]?
    let near_lng: Double?
    let near_lat: Double?

    init(_ query: SearchSuggestQuery) {
        q = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        lim = clampedLimit(query.limit)
        kinds = query.kinds.isEmpty ? nil : query.kinds.map(\.rawValue).sorted()
        // A point needs both halves.
        let hasPoint = query.nearLatitude != nil && query.nearLongitude != nil
        near_lng = hasPoint ? query.nearLongitude : nil
        near_lat = hasPoint ? query.nearLatitude : nil
    }
}

/// Keys match the SQL argument names of `suggested_artists`.
struct SuggestedArtistsRPCParams: Encodable, Equatable {
    let lim: Int
    let near_lng: Double?
    let near_lat: Double?

    init(limit: Int, nearLatitude: Double?, nearLongitude: Double?) {
        lim = clampedLimit(limit)
        let hasPoint = nearLatitude != nil && nearLongitude != nil
        near_lng = hasPoint ? nearLongitude : nil
        near_lat = hasPoint ? nearLatitude : nil
    }
}

/// Keys match the SQL argument names of `artist_shows`.
struct ArtistShowsRPCParams: Encodable, Equatable {
    let artist: UUID
    let show_year: Int?
    let period: String
    let near: Bool
    let sort: String
    let near_lng: Double?
    let near_lat: Double?

    init(_ query: ArtistShowsQuery) {
        artist = query.artistID
        show_year = query.year
        period = query.period.rawValue
        near = query.nearMe
        sort = query.sort.rawValue
        let hasPoint = query.nearLatitude != nil && query.nearLongitude != nil
        near_lng = hasPoint ? query.nearLongitude : nil
        near_lat = hasPoint ? query.nearLatitude : nil
    }
}

/// Keys match the SQL argument names of `follow_artist`.
struct FollowArtistRPCParams: Encodable, Equatable {
    let artist: UUID
    let follow: Bool
}

// MARK: - RPC decoding

nonisolated struct SimilarShowsQuery: Encodable, Equatable {
    let artist: UUID
    let near_lng: Double?
    let near_lat: Double?
}

private nonisolated struct GenreRow: Decodable {
    let genres: [String]
}

private nonisolated struct FriendRow: Decodable {
    let id: UUID
    let username: String?
    let displayName: String?
    let avatarUrl: String?
}

private nonisolated struct HitRow: Decodable {
    let kind: String
    let id: UUID?
    let title: String
    let meta: String?
    let artistId: UUID?
    let imageUrl: String?
    let thumbUrl: String?
    let startsAt: Date?
    let day: String?
    let isPast: Bool?
    let venueName: String?
    let city: String?
    let lat: Double?
    let lng: Double?
    let onTour: Bool?
    let following: Bool?
    let myScore: Int?
}

private nonisolated struct SuggestedRow: Decodable {
    let artistId: UUID
    let name: String
    let imageUrl: String?
    let thumbUrl: String?
    let reason: String
    let friendId: UUID?
    let friendName: String?
    let friendUsername: String?
    let onTour: Bool
    let following: Bool
}

private nonisolated struct ShowRow: Decodable {
    let eventId: UUID
    let name: String
    let venueName: String
    let city: String?
    let region: String?
    let startsAt: Date
    let day: String?
    let isPast: Bool
    let lat: Double?
    let lng: Double?
    let distanceM: Double?
    let myScore: Int?
    let myWristbandId: UUID?
    let friendsThere: [FriendRow]
    let friendsThereCount: Int
}

/// Rows with a kind or reason this build doesn't know, or a show with no valid day, are dropped so the
/// rest of the array still decodes.
enum SearchRPCDecoding {
    static func decodeArtistPhoto(_ data: Data) throws -> ArtistPhoto? {
        struct Row: Decodable {
            let imageUrl, thumbUrl, imageCredit, imageCreditUrl: String?
        }
        let row = try decoder().decode(Row.self, from: data)
        let page = httpsURL(row.imageCreditUrl).flatMap { $0.host() == "commons.wikimedia.org" ? $0 : nil }
        let text = row.imageCredit?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let credit = text.isEmpty ? nil : PhotoCredit(text: text, pageURL: page)
        func valid(_ value: String?) -> URL? {
            guard let url = httpsURL(value), let host = url.host(), !host.isEmpty else { return nil }
            if host.hasSuffix(".wikimedia.org") && credit == nil { return nil }
            return url
        }
        let thumb = valid(row.thumbUrl)
        guard let url = valid(row.imageUrl) ?? thumb else { return nil }
        return ArtistPhoto(url: url, alternate: thumb == url ? nil : thumb, credit: credit)
    }


    static func decodeHits(_ data: Data) throws -> [SearchHit] {
        try decoder().decode([HitRow].self, from: data).compactMap(hit)
    }

    static func decodeSuggestedArtists(_ data: Data) throws -> [SuggestedArtist] {
        try decoder().decode([SuggestedRow].self, from: data).compactMap(suggested)
    }

    static func decodeSimilarShows(_ data: Data) throws -> [SimilarShow] {
        struct Row: Decodable {
            let id: UUID
            let artistName: String
            let venueName: String
            let venueCity: String?
            let localDate: String
            let sharedGenre: String
        }
        return try decoder().decode([Row].self, from: data).compactMap { row in
            guard let day = ShowDay(isoDate: row.localDate) else { return nil }
            return SimilarShow(id: row.id, artistName: row.artistName, venueName: row.venueName,
                               venueCity: row.venueCity, day: day, sharedGenre: row.sharedGenre)
        }
    }

    static func decodeArtistShows(_ data: Data, avatarBase: URL? = SupabaseClientProvider.projectURL) throws -> [ArtistShow] {
        try decoder().decode([ShowRow].self, from: data).compactMap { show($0, avatarBase: avatarBase) }
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = iso8601Fractional.date(from: string) ?? iso8601.date(from: string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode date string: \(string)")
            }
            return date
        }
        return decoder
    }

    private static func hit(_ row: HitRow) -> SearchHit? {
        guard let kind = SearchHitKind(rawValue: row.kind) else { return nil }
        let id: String
        switch kind {
        case .artist:
            guard let uuid = row.id else { return nil }
            id = "artist:\(uuid.uuidString.lowercased())"
        case .show:
            guard let uuid = row.id else { return nil }
            id = "show:\(uuid.uuidString.lowercased())"
        case .venue:
            id = "venue:\(row.title.lowercased())|\((row.city ?? "").lowercased())"
        }
        let day = row.day.flatMap(ShowDay.init(isoDate:))
        if kind == .show && day == nil { return nil }
        return SearchHit(
            id: id, kind: kind, entityID: row.id, title: row.title, meta: row.meta ?? "",
            artistID: row.artistId, imageURL: httpsURL(row.thumbUrl) ?? httpsURL(row.imageUrl),
            startsAt: row.startsAt, day: day, isPast: row.isPast ?? false,
            venueName: row.venueName, city: row.city, latitude: row.lat, longitude: row.lng,
            onTour: row.onTour ?? false, isFollowing: row.following ?? false, myScore: row.myScore
        )
    }

    private static func suggested(_ row: SuggestedRow) -> SuggestedArtist? {
        let reason: SuggestionReason
        switch row.reason {
        case "friend_loves":
            guard let friendID = row.friendId else { return nil }
            reason = .friendLoves(friend: FriendRef(id: friendID, displayName: row.friendName, username: row.friendUsername))
        case "near_you": reason = .nearYou
        case "on_tour": reason = .onTour
        default: return nil
        }
        let artist = ArtistRef(
            id: row.artistId, name: row.name, imageURL: httpsURL(row.imageUrl), thumbURL: httpsURL(row.thumbUrl),
            onTour: row.onTour, isFollowing: row.following
        )
        return SuggestedArtist(artist: artist, reason: reason)
    }

    private static func show(_ row: ShowRow, avatarBase: URL?) -> ArtistShow? {
        guard let day = row.day.flatMap(ShowDay.init(isoDate:)) else { return nil }
        return ArtistShow(
            id: row.eventId, name: row.name, venueName: row.venueName, city: row.city, region: row.region,
            startsAt: row.startsAt, day: day, isPast: row.isPast, latitude: row.lat, longitude: row.lng,
            distanceMeters: row.distanceM, myScore: row.myScore, myWristbandID: row.myWristbandId,
            friendsThere: row.friendsThere.map { friend in
                FriendRef(
                    id: friend.id, displayName: friend.displayName, username: friend.username,
                    avatarURL: avatarBase.flatMap { AvatarStorage.publicURL(path: friend.avatarUrl, base: $0) }
                )
            },
            friendsThereCount: row.friendsThereCount
        )
    }

    private static func httpsURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), url.scheme == "https" else { return nil }
        return url
    }
}

// MARK: - Preview repository

#if DEBUG
import UIKit

/// Canned repository for previews: no network.
struct PreviewSearchRepository: SearchRepository {
    func artistPhoto(id: UUID) async throws -> ArtistPhoto? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("artist-header.png")
        try PreviewImage.sample.pngData()?.write(to: url)
        return ArtistPhoto(url: url, alternate: nil, credit: PhotoCredit(text: "Sample photo"))
    }

    func similarShows(_ query: SimilarShowsQuery) async throws -> [SimilarShow] {
        guard let day = ShowDay(isoDate: "2027-04-19") else { return [] }
        return [SimilarShow(id: UUID(), artistName: "Cleo Sol", venueName: "Northern Alberta Jubilee Auditorium",
                            venueCity: "Edmonton", day: day, sharedGenre: "neo soul")]
    }

    func artistGenres(artistID: UUID) async throws -> [String] {
        ["Alternative R&B", "Neo soul", "Contemporary rhythm and blues"]
    }

    func suggest(_ query: SearchSuggestQuery) async throws -> [SearchHit] {
        let matches = SearchFixtures.hits.filter { hit in
            (query.kinds.isEmpty || query.kinds.contains(hit.kind)) && hit.title.localizedStandardContains(query.text)
        }
        return Array(matches.prefix(query.limit))
    }
    func suggestedArtists(limit: Int, nearLatitude: Double?, nearLongitude: Double?) async throws -> [SuggestedArtist] {
        Array(SearchFixtures.suggestedArtists.prefix(limit))
    }
    func artistShows(_ query: ArtistShowsQuery) async throws -> [ArtistShow] {
        SearchFixtures.danielCaesarShows.filter { show in
            (query.year == nil || show.day.year == query.year)
                && (query.period == .all || (query.period == .past) == show.isPast)
        }
        .sorted { query.sort == .oldest ? $0.day < $1.day : $0.day > $1.day }
    }
    func setFollowing(_ following: Bool, artistID: UUID) async throws -> Bool { following }
    func event(id: UUID) async throws -> Event {
        if id == ExploreFixtures.pastShow.id {
            return Event.placeholder(id: id, source: "setlistfm")
        }
        guard let show = SearchFixtures.danielCaesarShows.first(where: { $0.id == id }) else { return Event.placeholder(id: id) }
        return Event(
            id: show.id, name: show.name, venueName: show.venueName, venueCity: show.city, startsAt: show.startsAt,
            year: show.day.year, source: "seed", sourceId: "seed-\(show.id.uuidString)", artistName: show.name
        )
    }
}
#endif
