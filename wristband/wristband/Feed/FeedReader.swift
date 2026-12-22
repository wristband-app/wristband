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
    /// How many wristbands the viewer owns (decides the new-account empty state).
    func myWristbandCount() async throws -> Int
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
        if LocalGuestReads.isActive(client) {
            return FeedPage(items: [], next: nil)
        }
        let (client, userID) = try session()

        let rows: [FeedRow]
        do {
            rows = try await client.rpc("discover_feed", params: FeedParameters(cursor: cursor, limit: limit))
                .select("*,cursor_time:created_at")
                .execute().value
        } catch let error as PostgrestError where error.code == "PGRST202" {
            // Keep community posts available until the mixed feed migration is live.
            var query = client.from("wristbands")
                .select("id,score,note,note_hidden,created_at,cursor_time:created_at,owner:profiles!inner(id,username,display_name,avatar_url),event:events(\(Event.selectColumns)),photos:wristband_photos(id,wristband_id,path,position)")
                .neq("user_id", value: userID.uuidString)
            if let cursor { query = query.or(cursor.olderRowsFilter) }
            rows = try await query.order("created_at", ascending: false)
                .order("id", ascending: false).limit(limit).execute().value
        }
        return try FeedPage(rows: rows, limit: limit)
    }

    func myWristbandCount() async throws -> Int {
        if LocalGuestReads.isActive(client) { return 0 }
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

    func stories() async throws -> [DiscoverStory] {
        if LocalGuestReads.isActive(client) { return [] }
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
    func stories() async throws -> [DiscoverStory] { [] }

    enum Mode { case loaded, newAccount, empty, loading, failing }
    var mode: Mode = .loaded

    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage {
        try await gate()
        switch mode {
        case .newAccount, .empty: return FeedPage(items: [], next: nil)
        default: return FeedPage(items: FeedFixtures.items().map(FeedPost.community), next: nil)
        }
    }

    func myWristbandCount() async throws -> Int {
        try await gate()
        return mode == .newAccount ? 0 : 11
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
