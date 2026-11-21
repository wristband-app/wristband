//
//  FeedReader.swift
//  wristband
//
//  Protocol seam for the Feed (F7-02). `SupabaseFeedReader` is the live conformance; inject a
//  stub in tests. No migration: every read is a select the existing RLS already allows
//  (follows, wristbands + embedded profiles/events, events).
//
//  Only this file imports the Supabase SDK within the Feed feature.
//

import Foundation
import Supabase

// MARK: - Protocol

protocol FeedReader: Sendable {
    /// Wristbands of people the viewer follows, newest logged first.
    func friendsFeed(limit: Int) async throws -> [FeedItem]
    /// How many wristbands the viewer owns (decides the new-account empty state).
    func myWristbandCount() async throws -> Int
    /// Events starting in `[start, start + days)`, soonest first.
    /// Only events whose `venue_city` equals `city` (case-insensitive) when it is non-nil.
    func thisWeek(from start: Date, days: Int, limit: Int, city: String?) async throws -> [Event]
    /// The viewer's `profiles.city`, or nil when unset.
    func myCity() async throws -> String?
}

/// Thrown when there is no Supabase client or no signed-in session.
enum FeedReaderError: Error, Equatable {
    case notConfigured
}

private let iso8601: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
}()

// MARK: - Supabase implementation

struct SupabaseFeedReader: FeedReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    /// The reader the app uses.
    static var live: SupabaseFeedReader {
        SupabaseFeedReader(client: SupabaseClientProvider.shared)
    }

    func friendsFeed(limit: Int) async throws -> [FeedItem] {
        let (client, userID) = try session()

        struct FolloweeRow: Decodable { let followee_id: UUID }
        struct Row: Decodable {
            struct Owner: Decodable {
                let id: UUID
                let username: String?
                let display_name: String?
                let avatar_url: String?
            }
            let id: UUID
            let score: Int
            let note: String?
            let created_at: Date
            let user_id: UUID
            let owner: Owner
            let event: Event
        }

        let followees: [FolloweeRow] = try await client
            .from("follows")
            .select("followee_id")
            .eq("follower_id", value: userID.uuidString)
            .execute()
            .value
        // An empty `in` list is undefined in PostgREST, so skip the second call.
        guard !followees.isEmpty else { return [] }

        // RLS limits the rows to friends/everyone wristbands of followees; the filter narrows to them.
        let rows: [Row] = try await client
            .from("wristbands")
            .select("id,score,note,created_at,user_id,owner:profiles!inner(id,username,display_name,avatar_url),event:events(id,name,venue_name,venue_city,starts_at,year,source,source_id)")
            .in("user_id", values: followees.map { $0.followee_id.uuidString })
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        return rows.map {
            FeedItem(
                id: $0.id, ownerID: $0.user_id, ownerDisplayName: $0.owner.display_name,
                ownerUsername: $0.owner.username, score: $0.score, note: $0.note,
                createdAt: $0.created_at, event: $0.event,
                ownerAvatarURL: AvatarStorage.publicURL(path: $0.owner.avatar_url)
            )
        }
    }

    func myWristbandCount() async throws -> Int {
        let (client, userID) = try session()
        // The user_id filter is required: RLS also returns other people's visible rows.
        let count = try await client
            .from("wristbands")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userID.uuidString)
            .execute()
            .count
        return count ?? 0
    }

    func thisWeek(from start: Date, days: Int, limit: Int, city: String?) async throws -> [Event] {
        guard let client else { throw FeedReaderError.notConfigured }
        let end = Calendar.current.date(byAdding: .day, value: days, to: start) ?? start.addingTimeInterval(Double(days) * 86_400)
        var query = client
            .from("events")
            .select("id,name,venue_name,venue_city,starts_at,year,source,source_id")
            .gte("starts_at", value: iso8601.string(from: start))
            .lt("starts_at", value: iso8601.string(from: end))
        if let city {
            // Escape LIKE wildcards so the city is matched literally.
            let escaped = city.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "%", with: "\\%")
                .replacingOccurrences(of: "_", with: "\\_")
            query = query.ilike("venue_city", pattern: escaped)
        }
        return try await query
            .order("starts_at", ascending: true)
            .limit(limit)
            .execute()
            .value
    }

    func myCity() async throws -> String? {
        let (client, userID) = try session()
        struct Row: Decodable { let city: String? }
        let rows: [Row] = try await client
            .from("profiles")
            .select("city")
            .eq("id", value: userID.uuidString)
            .execute()
            .value
        return rows.first?.city
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw FeedReaderError.notConfigured
        }
        return (client, userID)
    }
}

// MARK: - Preview reader

#if DEBUG
/// Canned reader for previews. `.loading` never returns; `.failing` always throws.
struct PreviewFeedReader: FeedReader {
    enum Mode { case loaded, newAccount, noFriendActivity, noCarousel, loading, failing }
    var mode: Mode = .loaded

    func friendsFeed(limit: Int) async throws -> [FeedItem] {
        try await gate()
        switch mode {
        case .newAccount, .noFriendActivity: return []
        default: return FeedFixtures.items()
        }
    }

    func myWristbandCount() async throws -> Int {
        try await gate()
        return mode == .newAccount ? 0 : 11
    }

    func thisWeek(from start: Date, days: Int, limit: Int, city: String?) async throws -> [Event] {
        try await gate()
        return mode == .noCarousel ? [] : FeedFixtures.thisWeek()
    }

    func myCity() async throws -> String? {
        try await gate()
        return nil
    }

    private func gate() async throws {
        switch mode {
        case .loading: try await Task.sleep(for: .seconds(3600))
        case .failing: throw FeedReaderError.notConfigured
        default: break
        }
    }
}
#endif
