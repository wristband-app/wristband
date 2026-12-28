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
/// Results are ordered by score descending.
protocol FriendsEventWristbandsReader: Sendable {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry]
}

// MARK: - Errors

enum FriendsEventWristbandsReaderError: Error {
    /// The Supabase client is not configured or there is no active session.
    case notConfigured
}

// MARK: - Decodable helpers (file-private)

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

/// Live `FriendsEventWristbandsReader` backed by one PostgREST call.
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

        // One join, so the request stays small however many people you follow. Profiles needs its
        // foreign key named: `wristband_companions` links the two tables as well.
        let wristbandRows: [WristbandWithProfile] = try await client
            .from("wristbands")
            .select("score,note,note_hidden,user:profiles!wristbands_user_id_fkey!inner(id,username,display_name,avatar_url,follows!follows_followee_id_fkey!inner(follower_id))")
            .eq("event_id", value: eventID.uuidString)
            .eq("user.follows.follower_id", value: currentUID.uuidString)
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
