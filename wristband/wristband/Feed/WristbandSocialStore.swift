//
//  WristbandSocialStore.swift
//  wristband
//
//  Likes and one-level replies for a visible wristband.
//

import Foundation
import Observation
import Supabase

struct WristbandSocialCounts: Equatable, Sendable {
    var likeCount: Int = 0
    var replyCount: Int = 0
    var liked: Bool = false
}

struct WristbandReply: Identifiable, Equatable, Sendable {
    let id: UUID
    let authorName: String
    let body: String
    let createdAt: Date
}

@MainActor
@Observable
final class WristbandSocialStore {
    private(set) var counts: [UUID: WristbandSocialCounts] = [:]
    private(set) var replies: [WristbandReply] = []
    private(set) var replyError: String?
    private(set) var isLoadingReplies = false
    var replyDraft = ""

    private let client: SupabaseClient?

    init(client: SupabaseClient? = SupabaseClientProvider.shared) {
        self.client = client
    }

    func counts(for id: UUID) -> WristbandSocialCounts {
        counts[id] ?? WristbandSocialCounts()
    }

    func loadCounts(for ids: [UUID]) async {
        guard let client, !ids.isEmpty else { return }
        do {
            let likes: [LikeRow] = try await client
                .from("wristband_likes")
                .select("user_id,wristband_id")
                .in("wristband_id", values: ids.map(\.uuidString))
                .execute()
                .value
            let replyRows: [ReplyIDRow] = try await client
                .from("wristband_replies")
                .select("wristband_id")
                .in("wristband_id", values: ids.map(\.uuidString))
                .execute()
                .value
            let me = client.auth.currentUser?.id
            var next: [UUID: WristbandSocialCounts] = [:]
            for id in ids { next[id] = WristbandSocialCounts() }
            for like in likes {
                var row = next[like.wristband_id] ?? WristbandSocialCounts()
                row.likeCount += 1
                if like.user_id == me { row.liked = true }
                next[like.wristband_id] = row
            }
            for reply in replyRows {
                var row = next[reply.wristband_id] ?? WristbandSocialCounts()
                row.replyCount += 1
                next[reply.wristband_id] = row
            }
            counts.merge(next) { _, new in new }
        } catch {
            // Counts stay at the last successful load. The feed itself is unchanged.
        }
    }

    func toggleLike(wristbandID: UUID) async {
        guard let client, let me = client.auth.currentUser?.id else { return }
        var current = counts(for: wristbandID)
        let wasLiked = current.liked
        current.liked.toggle()
        current.likeCount = max(0, current.likeCount + (wasLiked ? -1 : 1))
        counts[wristbandID] = current
        do {
            if wasLiked {
                try await client
                    .from("wristband_likes")
                    .delete()
                    .eq("user_id", value: me.uuidString)
                    .eq("wristband_id", value: wristbandID.uuidString)
                    .execute()
            } else {
                try await client
                    .from("wristband_likes")
                    .insert(LikeInsert(user_id: me, wristband_id: wristbandID))
                    .execute()
            }
        } catch {
            current.liked = wasLiked
            current.likeCount = max(0, current.likeCount + (wasLiked ? 1 : -1))
            counts[wristbandID] = current
        }
    }

    func loadReplies(wristbandID: UUID) async {
        replyError = nil
        replies = []
        isLoadingReplies = true
        defer { isLoadingReplies = false }
        guard let client else {
            replies = []
            replyError = "We couldn't load replies."
            return
        }
        do {
            let rows: [ReplyRow] = try await client
                .from("wristband_replies")
                .select("id,body,created_at,profile:profiles(display_name,username)")
                .eq("wristband_id", value: wristbandID.uuidString)
                .order("created_at", ascending: true)
                .execute()
                .value
            replies = rows.map { row in
                let name = row.profile?.display_name?.trimmingCharacters(in: .whitespacesAndNewlines)
                let username = row.profile?.username
                return WristbandReply(
                    id: row.id,
                    authorName: (name?.isEmpty == false ? name : nil) ?? username ?? "Someone",
                    body: row.body,
                    createdAt: row.created_at
                )
            }
        } catch {
            replyError = "We couldn't load replies."
        }
    }

    func sendReply(wristbandID: UUID) async {
        let body = replyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, body.count <= 500 else { return }
        guard let client, let me = client.auth.currentUser?.id else {
            replyError = "Please sign in to reply."
            return
        }
        do {
            try await client
                .from("wristband_replies")
                .insert(ReplyInsert(wristband_id: wristbandID, user_id: me, body: body))
                .execute()
            replyDraft = ""
            var current = counts(for: wristbandID)
            current.replyCount += 1
            counts[wristbandID] = current
            await loadReplies(wristbandID: wristbandID)
        } catch {
            replyError = "We couldn't post that reply."
        }
    }
}

private struct LikeRow: Decodable {
    let user_id: UUID
    let wristband_id: UUID
}

private struct ReplyIDRow: Decodable {
    let wristband_id: UUID
}

private struct LikeInsert: Encodable {
    let user_id: UUID
    let wristband_id: UUID
}

private struct ReplyInsert: Encodable {
    let wristband_id: UUID
    let user_id: UUID
    let body: String
}

private struct ReplyRow: Decodable {
    struct Profile: Decodable {
        let display_name: String?
        let username: String?
    }
    let id: UUID
    let body: String
    let created_at: Date
    let profile: Profile?
}
