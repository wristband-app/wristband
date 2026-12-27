//
//  FriendsEventWristbandsReader.swift
//  wristband
//
//  Protocol seam for fetching friends' wristbands for a given event (F3-01).
//  `SupabaseFriendsEventWristbandsReader` is the live conformance.
//
//  Only this file imports the Supabase SDK within the Event feature for this read.
//

import Foundation
import Supabase

// MARK: - Protocol

/// Fetches wristbands belonging to users the current viewer follows for a given event.
///
/// Results are ordered by score descending. An empty follow set short-circuits to `[]`
/// without issuing the second PostgREST query.
protocol FriendsEventWristbandsReader: Sendable {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry]
}

// MARK: - Errors

enum FriendsEventWristbandsReaderError: Error {
    /// The Supabase client is not configured or there is no active session.
    case notConfigured
}

// MARK: - Decodable helpers (file-private)

private struct FolloweeRow: Decodable {
    let followeeId: UUID

    enum CodingKeys: String, CodingKey {
        case followeeId = "followee_id"
    }
}

private struct WristbandWithProfile: Decodable {
    let score: Int?
    let note: String?
    let noteHidden: Bool
    let user: EmbeddedProfile

    enum CodingKeys: String, CodingKey {
        case score, note, user
        case noteHidden = "note_hidden"
    }

    struct EmbeddedProfile: Decodable {
        let id: UUID
        let username: String?
        let displayName: String?
        let avatarPath: String?

        enum CodingKeys: String, CodingKey {
            case id
            case username
            case displayName = "display_name"
            case avatarPath  = "avatar_url"
        }
    }
}

// MARK: - Supabase implementation

/// Live `FriendsEventWristbandsReader` backed by two PostgREST calls.
///
/// 1. Fetches the current user's follow list (`follows.followee_id`).
/// 2. Fetches wristbands for those followees at the given event, embedding each
///    owner's profile via `user:profiles!inner(...)`.
///
/// An empty follow set short-circuits after step 1 so we never issue a `.in()`
/// with zero values (undefined behaviour in PostgREST).
struct SupabaseFriendsEventWristbandsReader: FriendsEventWristbandsReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] {
        guard let client else { throw FriendsEventWristbandsReaderError.notConfigured }
        guard let currentUID = client.auth.currentUser?.id else {
            throw FriendsEventWristbandsReaderError.notConfigured
        }

        // Step 1: fetch the viewer's follow list.
        let followeeRows: [FolloweeRow] = try await client
            .from("follows")
            .select("followee_id")
            .eq("follower_id", value: currentUID.uuidString)
            .execute()
            .value

        guard !followeeRows.isEmpty else { return [] }

        let followeeIDs = followeeRows.map { $0.followeeId.uuidString }

        // Step 2: fetch wristbands for those followees at this event.
        let wristbandRows: [WristbandWithProfile] = try await client
            .from("wristbands")
            .select("score,note,note_hidden,user:profiles!inner(id,username,display_name,avatar_url)")
            .eq("event_id", value: eventID.uuidString)
            .in("user_id", values: followeeIDs)
            .order("score", ascending: false)
            .execute()
            .value

        return wristbandRows.map { row in
            FriendWristbandEntry(
                ownerID: row.user.id,
                displayName: row.user.displayName ?? row.user.username ?? "Unknown",
                username: row.user.username ?? "",
                avatarURL: AvatarStorage.publicURL(path: row.user.avatarPath),
                score: row.score,
                note: NoteVisibility.shown(row.note, hidden: row.noteHidden)
            )
        }
    }
}
