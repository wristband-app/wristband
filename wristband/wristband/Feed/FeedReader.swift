//
//  FeedReader.swift
//  wristband
//
import Foundation
import Supabase

struct FeedCursor: Equatable, Sendable {
    // Keep Postgres microseconds intact. A round trip through Date can lose precision.
    let timestamp: String
    let id: UUID

    var olderRowsFilter: String {
        "created_at.lt.\"\(timestamp)\",and(created_at.eq.\"\(timestamp)\",id.lt.\(id.uuidString))"
    }
}

struct FeedPage: Sendable {
    let items: [FeedItem]
    let next: FeedCursor?
}

// MARK: - Protocol

protocol FeedReader: Sendable {
    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage
    /// How many wristbands the viewer owns (decides the new-account empty state).
    func myWristbandCount() async throws -> Int
}

/// Thrown when there is no Supabase client or no signed-in session.
enum FeedReaderError: Error, Equatable {
    case notConfigured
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
            let note_hidden: Bool
            let created_at: Date
            let cursor_time: String
            let user_id: UUID
            let owner: Owner
            let event: Event
        }

        // RLS enforces visibility and blocks. The viewer's own collection lives in My Shows.
        var query = client
            .from("wristbands")
            .select("id,score,note,note_hidden,created_at,cursor_time:created_at,user_id,owner:profiles!inner(id,username,display_name,avatar_url),event:events(\(Event.selectColumns))")
            .neq("user_id", value: userID.uuidString)
        if let cursor {
            query = query.or(cursor.olderRowsFilter)
        }
        let rows: [Row] = try await query
            .order("created_at", ascending: false)
            .order("id", ascending: false)
            .limit(limit)
            .execute()
            .value
        let items = rows.map {
            FeedItem(
                id: $0.id, ownerID: $0.user_id, ownerDisplayName: $0.owner.display_name,
                ownerUsername: $0.owner.username, score: $0.score,
                note: NoteVisibility.shown($0.note, hidden: $0.note_hidden),
                createdAt: $0.created_at, event: $0.event,
                ownerAvatarURL: AvatarStorage.publicURL(path: $0.owner.avatar_url)
            )
        }
        let next = rows.count == limit ? rows.last.map { FeedCursor(timestamp: $0.cursor_time, id: $0.id) } : nil
        return FeedPage(items: items, next: next)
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
    enum Mode { case loaded, newAccount, empty, loading, failing }
    var mode: Mode = .loaded

    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage {
        try await gate()
        switch mode {
        case .newAccount, .empty: return FeedPage(items: [], next: nil)
        default: return FeedPage(items: FeedFixtures.items(), next: nil)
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
