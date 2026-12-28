//
//  FeedReader.swift
//  wristband
//
import Foundation
import Supabase

struct FeedCursor: Equatable, Sendable {
    // Keep Postgres microseconds intact. A round trip through Date can lose precision.
    let timestamp: String
    let id: FeedPost.ID

    var olderRowsFilter: String {
        "created_at.lt.\"\(timestamp)\",and(created_at.eq.\"\(timestamp)\",id.lt.\(id.uuid.uuidString))"
    }
}

struct FeedPage: Sendable {
    let items: [FeedPost]
    let next: FeedCursor?
}

nonisolated struct FeedParameters: Encodable {
    let p_limit: Int
    let p_time: String?
    let p_id: UUID?
    let p_artist: Bool

    init(cursor: FeedCursor?, limit: Int) {
        p_limit = limit
        p_time = cursor?.timestamp
        p_id = cursor?.id.uuid
        if case .artist = cursor?.id { p_artist = true } else { p_artist = false }
    }
}

struct FeedRow: Decodable {
    struct Owner: Decodable {
        let id: UUID
        let username: String?
        let display_name: String?
        let avatar_url: String?
    }

    let id: UUID
    let is_artist: Bool?
    let created_at: Date
    let cursor_time: String
    let event: Event
    let owner: Owner?
    let score: Int?
    let note: String?
    let note_hidden: Bool?
    let average: Double?
    let photos: [WristbandPhoto]

    func post() throws -> FeedPost {
        if is_artist == true {
            guard id == event.id else { throw FeedReaderError.invalidRow }
            return .artist(ArtistPost(event: event, createdAt: created_at, average: average, photos: photos))
        }
        guard let owner else { throw FeedReaderError.invalidRow }
        return .community(FeedItem(
            id: id, ownerID: owner.id, ownerDisplayName: owner.display_name, ownerUsername: owner.username,
            score: score, note: NoteVisibility.shown(note, hidden: note_hidden ?? false),
            createdAt: created_at, event: event, ownerAvatarURL: AvatarStorage.publicURL(path: owner.avatar_url),
            photos: photos.sorted { $0.position < $1.position }
        ))
    }
}

extension FeedPage {
    init(rows: [FeedRow], limit: Int) throws {
        items = try rows.map { try $0.post() }
        if rows.count == limit, let last = rows.last, let post = items.last {
            next = FeedCursor(timestamp: last.cursor_time, id: post.id)
        } else {
            next = nil
        }
    }
}

// MARK: - Protocol

protocol FeedReader: Sendable {
    func stories() async throws -> [DiscoverStory]
    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage
    /// Shows the viewer saved or said they're going to that started in `[start, end)` and have no wristband yet, newest first.
    func unloggedShows(from start: Date, to end: Date) async throws -> [Event]
    /// Which of these shows the viewer already has a wristband for.
    func logged(in eventIDs: [UUID]) async throws -> Set<UUID>
}

extension FeedReader {
    func logged(in eventIDs: [UUID]) async throws -> Set<UUID> { [] }
    func unloggedShows(from start: Date, to end: Date) async throws -> [Event] { [] }
}

enum FeedReaderError: Error, Equatable {
    case notConfigured
    case invalidRow
}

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

    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage {
        let (client, userID) = try session()

        let rows: [FeedRow]
        do {
            rows = try await client.rpc("discover_feed", params: FeedParameters(cursor: cursor, limit: limit))
                .select("*,cursor_time:created_at")
                .execute().value
        } catch let error as PostgrestError where error.code == "PGRST202" {
            // Keep community posts available until the mixed feed migration is live.
            var query = client.from("wristbands")
                .select("id,score,note,note_hidden,created_at,cursor_time:created_at,owner:profiles!wristbands_user_id_fkey!inner(id,username,display_name,avatar_url),event:events(\(Event.selectColumns)),photos:wristband_photos(id,wristband_id,path,position)")
                .neq("user_id", value: userID.uuidString)
            if let cursor { query = query.or(cursor.olderRowsFilter) }
            rows = try await query.order("created_at", ascending: false)
                .order("id", ascending: false).limit(limit).execute().value
        }
        return try FeedPage(rows: rows, limit: limit)
    }

    func unloggedShows(from start: Date, to end: Date) async throws -> [Event] {
        struct Saved: Decodable { let event: Event }
        struct Logged: Decodable { let event_id: UUID }
        let (client, userID) = try session()
        let range = [start, end].map { $0.ISO8601Format() }
        func events(from table: String) async throws -> [Event] {
            var query = client.from(table)
                .select("event:events!inner(\(Event.selectColumns))")
                .eq("user_id", value: userID.uuidString)
                .gte("event.starts_at", value: range[0])
                .lt("event.starts_at", value: range[1])
            if table == "event_rsvps" { query = query.eq("status", value: "going") }
            let rows: [Saved] = try await query.execute().value
            return rows.map(\.event)
        }
        async let saved = events(from: "saved_events")
        async let going = events(from: "event_rsvps")
        var seen = Set<UUID>()
        let shows = try await (saved + going).filter { seen.insert($0.id).inserted }
        guard !shows.isEmpty else { return [] }
        let logged: [Logged] = try await client.from("wristbands")
            .select("event_id")
            .eq("user_id", value: userID.uuidString)
            .in("event_id", values: shows.map(\.id.uuidString))
            .execute().value
        let done = Set(logged.map(\.event_id))
        return shows.filter { !done.contains($0.id) }.sorted { $0.startsAt > $1.startsAt }
    }

    func logged(in eventIDs: [UUID]) async throws -> Set<UUID> {
        Set(try await SupabaseWristbandsReader(client: client).loggedScores(in: eventIDs).keys)
    }

    func stories() async throws -> [DiscoverStory] {
        struct Choice: Decodable { let genre: String }
        let (client, userID) = try session()
        let choices: [Choice] = try await client.from("genre_preferences")
            .select("genre").eq("user_id", value: userID.uuidString).execute().value
        guard !choices.isEmpty, client.auth.currentUser?.id == userID else { return [] }
        let rows: [DiscoverStory] = try await client.rpc(
            "discover_stories", params: ["p_genres": choices.map(\.genre)]
        ).execute().value
        return client.auth.currentUser?.id == userID ? rows : []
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
    var storyRows: [DiscoverStory] = []
    func stories() async throws -> [DiscoverStory] { storyRows }

    enum Mode { case loaded, empty, loading, failing }
    var mode: Mode = .loaded
    var unlogged: [Event] = []

    func unloggedShows(from start: Date, to end: Date) async throws -> [Event] { unlogged }

    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage {
        try await gate()
        switch mode {
        case .empty: return FeedPage(items: [], next: nil)
        default: return FeedPage(items: FeedFixtures.items().map(FeedPost.community), next: nil)
        }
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
