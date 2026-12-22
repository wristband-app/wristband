//
//  ExploreRepository.swift
//  wristband
//
//  Protocol seam for the Explore map (issue #153). `SupabaseExploreRepository` reads the
//  `explore_events` RPC (and `explore_search` for the full search, which finds shows from anywhere) and writes `event_rsvps`; inject a stub in tests. Saves are not here:
//  `SavedEventsClient` already toggles them.
//
//  Only this file imports the Supabase SDK within the Explore feature.
//

import Foundation
import Supabase

// One formatter per format, not one per call: a fetch parses up to ~600 dates. ISO8601DateFormatter
// is thread-safe but isn't marked Sendable in the Xcode 26.4 SDK CI uses, hence `(unsafe)`.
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

protocol ExploreRepository: Sendable {
    func picks(for request: ExplorePickRequest) async throws -> [ExplorePick]
    /// Events in the query's box (upcoming only unless the query has a date window), with friends going and the viewer's own RSVP.
    func events(_ query: ExploreQuery) async throws -> [ExploreEvent]
    /// Events from anywhere matching the query: upcoming first, nearest to its origin first, then past ones, most recent first.
    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent]
    /// Sets the viewer's RSVP; nil removes it.
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws
    /// Followed people going to the event, newest RSVP first.
    func friendsGoing(eventID: UUID) async throws -> [PersonResult]
    /// The viewer's onboarding city (`profiles.city`), used to centre the map without location.
    func myCity() async throws -> String?
}

/// Thrown when there is no Supabase client or no signed-in session.
enum ExploreRepositoryError: Error, Equatable {
    case notConfigured
}

// MARK: - Supabase implementation

struct SupabaseExploreRepository: ExploreRepository {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    /// The repository the app uses.
    static var live: SupabaseExploreRepository {
        SupabaseExploreRepository(client: SupabaseClientProvider.shared)
    }

    func picks(for request: ExplorePickRequest) async throws -> [ExplorePick] {
        guard let client, client.auth.currentUser?.id == request.viewer else {
            throw ExploreRepositoryError.notConfigured
        }
        let rows: [ExplorePick] = try await client
            .rpc("explore_picks", params: ["event_ids": request.eventIDs])
            .execute().value
        guard client.auth.currentUser?.id == request.viewer else { throw CancellationError() }
        return rows
    }

    func events(_ query: ExploreQuery) async throws -> [ExploreEvent] {
        guard let client else { throw ExploreRepositoryError.notConfigured }
        if LocalGuestReads.isActive(client) {
            return try await GuestExploreEvents.events(client: client, query: query)
        }
        let data = try await client
            .rpc("explore_events", params: ExploreRPCParams(query))
            .execute()
            .data
        return try ExploreRPCDecoding.decode(data)
    }

    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent] {
        guard let client else { throw ExploreRepositoryError.notConfigured }
        if LocalGuestReads.isActive(client) {
            return try await GuestExploreEvents.search(client: client, query: query)
        }
        let data = try await client
            .rpc("explore_search", params: ExploreSearchRPCParams(query))
            .execute()
            .data
        return try ExploreRPCDecoding.decode(data)
    }

    func myCity() async throws -> String? {
        if LocalGuestReads.isActive(client) { return nil }
        guard let client, let userID = client.auth.currentUser?.id else {
            throw ExploreRepositoryError.notConfigured
        }
        struct Row: Decodable { let city: String? }
        let rows: [Row] = try await client
            .from("profiles")
            .select("city")
            .eq("id", value: userID.uuidString)
            .execute()
            .value
        return rows.first?.city
    }

    func friendsGoing(eventID: UUID) async throws -> [PersonResult] {
        if LocalGuestReads.isActive(client) { return [] }
        guard let client, let userID = client.auth.currentUser?.id else {
            throw ExploreRepositoryError.notConfigured
        }
        // Who is visible is decided only by the `event_rsvps select visible` RLS policy.
        let data = try await client
            .from("event_rsvps")
            .select("created_at, profiles!inner(id, username, display_name, avatar_url, city)")
            .eq("event_id", value: eventID.uuidString)
            .eq("status", value: RSVPStatus.going.rawValue)
            .neq("user_id", value: userID.uuidString)
            .order("created_at", ascending: false)
            .limit(Self.friendsGoingLimit)
            .execute()
            .data
        return try ExploreFriendsDecoding.decode(data)
    }

    private static let friendsGoingLimit = 200

    /// Visibility of RSVPs is the `event_rsvps select visible` policy in
    /// `supabase/migrations/20261201120000_explore_data.sql`; a privacy change replaces that policy.
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw ExploreRepositoryError.notConfigured
        }
        if let status {
            struct Row: Encodable {
                let user_id: UUID
                let event_id: UUID
                let status: String
            }
            try await client
                .from("event_rsvps")
                .upsert(Row(user_id: userID, event_id: eventID, status: status.rawValue), onConflict: "user_id,event_id")
                .execute()
        } else {
            try await client
                .from("event_rsvps")
                .delete()
                .eq("user_id", value: userID.uuidString)
                .eq("event_id", value: eventID.uuidString)
                .execute()
        }
    }
}

// MARK: - RPC params

/// Keys match the SQL argument names of `explore_events`. Nil optionals are left out so the
/// SQL defaults apply.
struct ExploreRPCParams: Encodable, Equatable {
    let min_lng: Double
    let min_lat: Double
    let max_lng: Double
    let max_lat: Double
    let categories: [String]?
    let from_ts: String?
    let to_ts: String?
    let sort: String
    let user_lng: Double?
    let user_lat: Double?
    let lim: Int
    /// Sent only when on, so a database without the free_only migration still serves Explore.
    let free_only: Bool?

    init(_ query: ExploreQuery) {
        min_lng = query.minLongitude
        min_lat = query.minLatitude
        max_lng = query.maxLongitude
        max_lat = query.maxLatitude
        categories = query.categories.isEmpty ? nil : query.categories.map(\.rawValue).sorted()
        from_ts = query.from.map(iso8601.string(from:))
        to_ts = query.to.map(iso8601.string(from:))
        sort = query.sort.rawValue
        // A point needs both halves.
        let hasPoint = query.userLatitude != nil && query.userLongitude != nil
        user_lng = hasPoint ? query.userLongitude : nil
        user_lat = hasPoint ? query.userLatitude : nil
        lim = query.limit
        free_only = query.freeOnly ? true : nil
    }
}

/// Keys match the SQL argument names of `explore_search`. Nil optionals are left out so the SQL
/// defaults apply.
struct ExploreSearchRPCParams: Encodable, Equatable {
    let q: String
    let categories: [String]?
    let from_ts: String?
    let to_ts: String?
    let near_lng: Double?
    let near_lat: Double?
    let lim: Int

    init(_ query: ExploreSearchQuery) {
        q = query.text
        categories = query.categories.isEmpty ? nil : query.categories.map(\.rawValue).sorted()
        from_ts = query.from.map(iso8601.string(from:))
        to_ts = query.to.map(iso8601.string(from:))
        // A point needs both halves.
        let hasPoint = query.nearLatitude != nil && query.nearLongitude != nil
        near_lng = hasPoint ? query.nearLongitude : nil
        near_lat = hasPoint ? query.nearLatitude : nil
        lim = query.limit
    }
}

// MARK: - RPC decoding

/// One `explore_events` row. Enum-like fields stay strings so a value this build doesn't know
/// can't fail the whole array.
nonisolated struct ExploreEventRow: Decodable {
    struct Friend: Decodable {
        let id: UUID
        let username: String?
        let displayName: String?
        let avatarUrl: String?
    }

    let id: UUID
    let name: String
    let category: String?
    let venueName: String
    let venueCity: String?
    let lat: Double
    let lng: Double
    let startsAt: Date
    let doorsAt: Date?
    let endsAt: Date?
    let priceMinCents: Int?
    let priceCurrency: String?
    let ticketUrl: String?
    let imageUrl: String?
    let thumbUrl: String?
    let artistName: String?
    let isNew: Bool
    let friendsGoing: [Friend]
    let friendsGoingCount: Int
    let friendsInterestedCount: Int
    let distanceM: Double?
    let myStatus: String?
    let saved: Bool
    // Absent on a database that predates photo credits, and null for photos without one.
    let imageCredit: String?
    let imageCreditUrl: String?
}

enum ExploreRPCDecoding {

    static func decode(_ data: Data, avatarBase: URL? = SupabaseClientProvider.projectURL) throws -> [ExploreEvent] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseDate(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode date string: \(string)")
            }
            return date
        }
        return try decoder.decode([ExploreEventRow].self, from: data).map { event($0, avatarBase: avatarBase) }
    }

    private static func event(_ row: ExploreEventRow, avatarBase: URL?) -> ExploreEvent {
        ExploreEvent(
            id: row.id,
            name: row.name,
            category: row.category.flatMap(EventCategory.init(rawValue:)) ?? .concert,
            venueName: row.venueName,
            venueCity: row.venueCity,
            latitude: row.lat,
            longitude: row.lng,
            startsAt: row.startsAt,
            doorsAt: row.doorsAt,
            endsAt: row.endsAt,
            priceMinCents: row.priceMinCents,
            priceCurrency: row.priceCurrency,
            ticketURL: httpsURL(row.ticketUrl),
            imageURL: httpsURL(row.imageUrl),
            thumbURL: httpsURL(row.thumbUrl),
            artistName: row.artistName,
            isNew: row.isNew,
            friendsGoing: row.friendsGoing.map { friend in
                FriendRef(
                    id: friend.id, displayName: friend.displayName, username: friend.username,
                    avatarURL: avatarBase.flatMap { AvatarStorage.publicURL(path: friend.avatarUrl, base: $0) }
                )
            },
            friendsGoingCount: row.friendsGoingCount,
            friendsInterestedCount: row.friendsInterestedCount,
            distanceMeters: row.distanceM,
            myStatus: row.myStatus.flatMap(RSVPStatus.init(rawValue:)),
            isSaved: row.saved,
            photoCredit: photoCredit(row)
        )
    }

    /// Only for an event that has an image and a non-blank credit; the page only when it is a Commons https URL.
    private static func photoCredit(_ row: ExploreEventRow) -> PhotoCredit? {
        guard httpsURL(row.imageUrl) != nil,
              let text = row.imageCredit?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let page = httpsURL(row.imageCreditUrl).flatMap { $0.host() == "commons.wikimedia.org" ? $0 : nil }
        return PhotoCredit(text: text, pageURL: page)
    }

    private static func httpsURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), url.scheme == "https" else { return nil }
        return url
    }

    /// PostgREST sends fractional seconds only when the value has them.
    private nonisolated static func parseDate(_ string: String) -> Date? {
        iso8601Fractional.date(from: string) ?? iso8601.date(from: string)
    }
}

// MARK: - Friends going decoding

enum ExploreFriendsDecoding {

    private nonisolated struct Row: Decodable {
        struct Profile: Decodable {
            let id: UUID
            let username: String?
            let displayName: String?
            let avatarUrl: String?
            let city: String?
        }
        let profiles: Profile
    }

    /// Keeps the server's order; skips profiles without a username (`PersonRow` needs one).
    static func decode(_ data: Data, avatarBase: URL? = SupabaseClientProvider.projectURL) throws -> [PersonResult] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode([Row].self, from: data).compactMap { row in
            guard let username = row.profiles.username, !username.isEmpty else { return nil }
            return PersonResult(
                id: row.profiles.id, username: username, displayName: row.profiles.displayName,
                avatarURL: avatarBase.flatMap { AvatarStorage.publicURL(path: row.profiles.avatarUrl, base: $0) },
                city: row.profiles.city
            )
        }
    }
}

// MARK: - Local guest public events

/// Reads `public.events` with the publishable key. Used when Continue as guest
/// cannot mint a session, so the map still shows upcoming shows.
enum GuestExploreEvents {
    private static let selectColumns =
        "id,name,category,venue_name,venue_city,venue_lat,venue_lng,starts_at,doors_at,ends_at,price_min_cents,price_currency,source_url,image_url,thumb_url,artist_name"

    static func events(client: SupabaseClient, query: ExploreQuery) async throws -> [ExploreEvent] {
        var builder = client.from("events")
            .select(selectColumns)
            .gte("venue_lat", value: query.minLatitude)
            .lte("venue_lat", value: query.maxLatitude)
            .gte("venue_lng", value: query.minLongitude)
            .lte("venue_lng", value: query.maxLongitude)
        if let from = query.from {
            builder = builder.gte("starts_at", value: iso8601.string(from: from))
        } else {
            builder = builder.gte("starts_at", value: iso8601.string(from: Date().addingTimeInterval(-4 * 60 * 60)))
        }
        if let to = query.to {
            builder = builder.lte("starts_at", value: iso8601.string(from: to))
        }
        if !query.categories.isEmpty {
            builder = builder.in("category", values: query.categories.map(\.rawValue).sorted())
        }
        if query.freeOnly {
            builder = builder.eq("price_min_cents", value: 0)
        }
        let data = try await builder
            .order("starts_at", ascending: true)
            .limit(min(max(query.limit, 1), 200))
            .execute()
            .data
        var events = try decode(data)
        if query.sort == .closest, let lat = query.userLatitude, let lng = query.userLongitude {
            events = events.map { event in
                var copy = event
                copy.distanceMeters = distanceMeters(
                    fromLat: lat, fromLng: lng, toLat: event.latitude, toLng: event.longitude
                )
                return copy
            }
            .sorted { ($0.distanceMeters ?? .greatestFiniteMagnitude) < ($1.distanceMeters ?? .greatestFiniteMagnitude) }
        }
        return events
    }

    static func search(client: SupabaseClient, query: ExploreSearchQuery) async throws -> [ExploreEvent] {
        let pattern = "%" + query.text.escapedForLike + "%"
        var builder = client.from("events")
            .select(selectColumns)
            .or("name.ilike.\(pattern),venue_name.ilike.\(pattern),artist_name.ilike.\(pattern),venue_city.ilike.\(pattern)")
        if let from = query.from {
            builder = builder.gte("starts_at", value: iso8601.string(from: from))
        }
        if let to = query.to {
            builder = builder.lte("starts_at", value: iso8601.string(from: to))
        }
        if !query.categories.isEmpty {
            builder = builder.in("category", values: query.categories.map(\.rawValue).sorted())
        }
        let data = try await builder
            .order("starts_at", ascending: true)
            .limit(min(max(query.limit, 1), 20))
            .execute()
            .data
        return try decode(data)
    }

    private static func decode(_ data: Data) throws -> [ExploreEvent] {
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
        return try decoder.decode([GuestExploreEventRow].self, from: data).compactMap { row in
            guard let lat = row.venueLat, let lng = row.venueLng else { return nil }
            return ExploreEvent(
                id: row.id,
                name: row.name,
                category: row.category.flatMap(EventCategory.init(rawValue:)) ?? .concert,
                venueName: row.venueName,
                venueCity: row.venueCity,
                latitude: lat,
                longitude: lng,
                startsAt: row.startsAt,
                doorsAt: row.doorsAt,
                endsAt: row.endsAt,
                priceMinCents: row.priceMinCents,
                priceCurrency: row.priceCurrency,
                ticketURL: httpsURL(row.sourceUrl),
                imageURL: httpsURL(row.imageUrl),
                thumbURL: httpsURL(row.thumbUrl),
                artistName: row.artistName
            )
        }
    }

    private static func httpsURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string), url.scheme == "https" else { return nil }
        return url
    }

    private static func distanceMeters(fromLat: Double, fromLng: Double, toLat: Double, toLng: Double) -> Double {
        let earth = 6_371_000.0
        let dLat = (toLat - fromLat) * .pi / 180
        let dLng = (toLng - fromLng) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(fromLat * .pi / 180) * cos(toLat * .pi / 180) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * earth * asin(min(1, sqrt(a)))
    }
}

private struct GuestExploreEventRow: Decodable {
    let id: UUID
    let name: String
    let category: String?
    let venueName: String
    let venueCity: String?
    let venueLat: Double?
    let venueLng: Double?
    let startsAt: Date
    let doorsAt: Date?
    let endsAt: Date?
    let priceMinCents: Int?
    let priceCurrency: String?
    let sourceUrl: String?
    let imageUrl: String?
    let thumbUrl: String?
    let artistName: String?
}

// MARK: - Preview repository

#if DEBUG
/// Canned repository for previews: no network.
struct PreviewExploreRepository: ExploreRepository {
    var result: Result<[ExploreEvent], Error> = .success(ExploreFixtures.events)
    var city: String? = nil

    func events(_ query: ExploreQuery) async throws -> [ExploreEvent] {
        try result.get().filter { event in
            (query.categories.isEmpty || query.categories.contains(event.category))
                && (!query.freeOnly || event.priceMinCents == 0)
        }
    }
    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent] {
        let matches = try result.get().filter { event in
            (query.categories.isEmpty || query.categories.contains(event.category))
                && [event.name, event.venueName, event.artistName ?? ""].contains { $0.localizedStandardContains(query.text) }
        }
        return Array(matches.prefix(query.limit))
    }
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {}
    func friendsGoing(eventID: UUID) async throws -> [PersonResult] { PreviewPeopleSearch.people }
    func picks(for request: ExplorePickRequest) async throws -> [ExplorePick] { [] }
    func myCity() async throws -> String? { city }
}
#endif
