//
//  FollowsClient.swift
//  wristband
//
//  Data seam for the follow graph (F7-01). Reader + writer protocols, the Supabase
//  conformance, and a DEBUG preview stub. RLS lives in 20261115120300_follows.sql.
//

import Foundation
import Supabase

// MARK: - Model and protocols

struct FollowGraph: Equatable, Sendable {
    /// Ids the signed-in user follows.
    var following: Set<UUID>
    /// Ids that follow the signed-in user.
    var followers: Set<UUID>
}

protocol FollowsReader: Sendable {
    func myFollowGraph() async throws -> FollowGraph
}

protocol FollowWriter: Sendable {
    /// `following == true` inserts (duplicate = success); false deletes (0 rows = success).
    func setFollowing(_ userID: UUID, _ following: Bool) async throws
}

enum FollowsError: Error, Equatable {
    /// No Supabase client or no active session.
    case notConfigured
}

// MARK: - Supabase implementation

struct SupabaseFollowsClient: FollowsReader, FollowWriter {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    static var live: SupabaseFollowsClient { .init(client: SupabaseClientProvider.shared) }

    func myFollowGraph() async throws -> FollowGraph {
        let (client, me) = try session()

        struct FolloweeRow: Decodable {
            let followeeID: UUID
            enum CodingKeys: String, CodingKey { case followeeID = "followee_id" }
        }
        struct FollowerRow: Decodable {
            let followerID: UUID
            enum CodingKeys: String, CodingKey { case followerID = "follower_id" }
        }

        // The server returns at most 1,000 rows at a time.
        @Sendable func allFollowing() async throws -> [FolloweeRow] {
            var rows: [FolloweeRow] = []
            while true {
                let page: [FolloweeRow] = try await client
                    .from("follows")
                    .select("followee_id")
                    .eq("follower_id", value: me.uuidString)
                    .order("followee_id")
                    .range(from: rows.count, to: rows.count + 999)
                    .execute()
                    .value
                rows += page
                if page.count < 1000 { return rows }
            }
        }
        async let followingRows = allFollowing()
        // shortcut: the 1,000 newest followers. Older ones read "Follow", not "Follow back".
        async let followerRows: [FollowerRow] = client
            .from("follows")
            .select("follower_id")
            .eq("followee_id", value: me.uuidString)
            .order("created_at", ascending: false)
            .execute()
            .value

        let (out, incoming) = try await (followingRows, followerRows)
        return FollowGraph(
            following: Set(out.map(\.followeeID)),
            followers: Set(incoming.map(\.followerID))
        )
    }

    func setFollowing(_ userID: UUID, _ following: Bool) async throws {
        let (client, me) = try session()

        if following {
            struct Row: Encodable {
                let follower_id: UUID
                let followee_id: UUID
            }
            do {
                // Insert, not upsert: `follows` has no UPDATE policy.
                _ = try await client
                    .from("follows")
                    .insert(Row(follower_id: me, followee_id: userID))
                    .execute()
            } catch let error as PostgrestError where error.code == "23505" {
                return // already following
            }
        } else {
            _ = try await client
                .from("follows")
                .delete()
                .eq("follower_id", value: me.uuidString)
                .eq("followee_id", value: userID.uuidString)
                .execute()
        }
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let me = client.auth.currentUser?.id else {
            throw FollowsError.notConfigured
        }
        return (client, me)
    }
}

// MARK: - Preview stub

#if DEBUG
/// Preview-only client. Graph: I follow Maya; Maya and Dev follow me.
/// So Maya = Following, Dev = Follow back, Nina = Follow.
struct PreviewFollowsClient: FollowsReader, FollowWriter {

    enum Mode: Sendable { case loaded, loading, failingWrites }

    static let me = UUID(uuidString: "00000000-0000-0000-0000-0000000000A0")!
    static let maya = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    static let dev = UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!
    static let nina = UUID(uuidString: "00000000-0000-0000-0000-0000000000A3")!

    var mode: Mode = .loaded

    init(_ mode: Mode = .loaded) { self.mode = mode }

    func myFollowGraph() async throws -> FollowGraph {
        if mode == .loading {
            try await Task.sleep(for: .seconds(3600))
        }
        return FollowGraph(following: [Self.maya], followers: [Self.maya, Self.dev])
    }

    func setFollowing(_ userID: UUID, _ following: Bool) async throws {
        try await Task.sleep(for: .milliseconds(400))
        if mode == .failingWrites { throw FollowsError.notConfigured }
    }
}
#endif
