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
    let authorID: UUID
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
    private(set) var isSendingReply = false
    var replyDraft = ""
    /// Matches the length check on `wristband_replies.body`.
    static let replyLimit = 500
    /// The wristband the sheet is showing, so a slow answer or an old draft can't land on another one.
    private var openWristbandID: UUID?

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
            var rows: [CountRow] = []
            // The function answers for at most 100 posts at a time.
            for start in stride(from: 0, to: ids.count, by: 100) {
                let page: [CountRow] = try await client
                    .rpc("wristband_social_counts", params: ["p_ids": Array(ids[start..<min(start + 100, ids.count)])])
                    .execute()
                    .value
                rows += page
            }
            let next = Dictionary(rows.map {
                ($0.wristband_id, WristbandSocialCounts(likeCount: $0.like_count, replyCount: $0.reply_count, liked: $0.liked))
            }, uniquingKeysWith: { first, _ in first })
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
        if openWristbandID != wristbandID { replyDraft = "" }
        openWristbandID = wristbandID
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
                .select("id,user_id,body,created_at,profile:profiles(display_name,username)")
                .eq("wristband_id", value: wristbandID.uuidString)
                .order("created_at", ascending: true)
                .execute()
                .value
            guard openWristbandID == wristbandID else { return }
            replies = rows.map { row in
                let name = row.profile?.display_name?.trimmingCharacters(in: .whitespacesAndNewlines)
                let username = row.profile?.username
                return WristbandReply(
                    id: row.id,
                    authorID: row.user_id,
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
        guard !body.isEmpty, !isSendingReply else { return }
        guard body.unicodeScalars.count <= Self.replyLimit else {
            replyError = "Replies can be up to \(Self.replyLimit) characters."
            return
        }
        guard let client, let me = client.auth.currentUser?.id else {
            replyError = "Please sign in to reply."
            return
        }
        isSendingReply = true
        defer { isSendingReply = false }
        do {
            try await client
                .from("wristband_replies")
                .insert(ReplyInsert(wristband_id: wristbandID, user_id: me, body: body))
                .execute()
            var current = counts(for: wristbandID)
            current.replyCount += 1
            counts[wristbandID] = current
            guard openWristbandID == wristbandID else { return } // another post's sheet is open now
            replyDraft = ""
            await loadReplies(wristbandID: wristbandID)
        } catch let error as PostgrestError where error.code == "53400" {
            replyError = "That's a lot of replies. Try again in a few minutes."
        } catch {
            replyError = "We couldn't post that reply."
        }
    }

    func isMine(_ reply: WristbandReply) -> Bool {
        reply.authorID == client?.auth.currentUser?.id
    }

    func deleteReply(_ reply: WristbandReply, wristbandID: UUID) async {
        guard let client else { return }
        do {
            try await client.from("wristband_replies").delete().eq("id", value: reply.id.uuidString).execute()
            replies.removeAll { $0.id == reply.id }
            var current = counts(for: wristbandID)
            current.replyCount = max(0, current.replyCount - 1)
            counts[wristbandID] = current
        } catch {
            replyError = "We couldn't delete that reply."
        }
    }
}

private struct CountRow: Decodable {
    let wristband_id: UUID
    let like_count: Int
    let reply_count: Int
    let liked: Bool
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
    let user_id: UUID
    let body: String
    let created_at: Date
    let profile: Profile?
}
