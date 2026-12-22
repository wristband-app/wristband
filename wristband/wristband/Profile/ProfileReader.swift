//
//  ProfileReader.swift
//  wristband
//
//  Protocol seam for the Profile screen (F5-01). `SupabaseProfileReader` is the live
//  conformance; inject a stub in tests. No migration: every read is a select that
//  existing RLS already allows (profiles, wristbands + embedded events, follows).
//

import Foundation
import Supabase

// MARK: - Protocol

protocol ProfileReader: Sendable {
    func myProfile() async throws -> ProfileHeader
    func myWristbands() async throws -> [ProfileWristband]
    func myFollowCounts() async throws -> FollowCounts
}

/// Thrown when there is no Supabase client or no signed-in session (or no profile row).
enum ProfileReaderError: Error, Equatable {
    case notConfigured
}

// MARK: - Supabase implementation

/// Profile reads include the category alongside the standard event columns.
nonisolated struct ProfileEventRow: Decodable {
    let event: Event
    let category: EventCategory?

    private enum CodingKeys: String, CodingKey { case category }

    init(from decoder: Decoder) throws {
        event = try Event(from: decoder)
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let value = try fields.decodeIfPresent(String.self, forKey: .category)
        category = value.flatMap(EventCategory.init(rawValue:))
    }
}

struct SupabaseProfileReader: ProfileReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    /// The reader the app uses.
    static var live: SupabaseProfileReader {
        SupabaseProfileReader(client: SupabaseClientProvider.shared)
    }

    func myProfile() async throws -> ProfileHeader {
        if LocalGuestReads.isActive(client) {
            return ProfileHeader(
                userID: AuthStore.localGuestID, username: "guest", displayName: "Guest", city: nil
            )
        }
        let (client, userID) = try session()

        struct Row: Decodable {
            let id: UUID
            let username: String?
            let display_name: String?
            let city: String?
            let avatar_url: String?
        }

        let rows: [Row] = try await client
            .from("profiles")
            .select("id,username,display_name,city,avatar_url")
            .eq("id", value: userID.uuidString)
            .limit(1)
            .execute()
            .value
        guard let row = rows.first else { throw ProfileReaderError.notConfigured }
        return ProfileHeader(userID: row.id, username: row.username, displayName: row.display_name, city: row.city,
                             avatarURL: AvatarStorage.publicURL(path: row.avatar_url))
    }

    func myWristbands() async throws -> [ProfileWristband] {
        if LocalGuestReads.isActive(client) { return [] }
        let (client, userID) = try session()
        return try await Self.wristbands(client: client, ownerID: userID)
    }

    /// One owner's wristbands, newest first. Shared with Friend profile (F7-05).
    /// The user_id filter is required: the wristbands SELECT policy also returns other
    /// people's rows this user is allowed to see (everyone / followees' friends).
    /// `ownerIsViewer` false (Friend profile) hides notes the server flagged `note_hidden`.
    static func wristbands(client: SupabaseClient, ownerID: UUID, ownerIsViewer: Bool = true) async throws -> [ProfileWristband] {
        struct Row: Decodable {
            let id: UUID
            let score: Int?
            let serial: Int
            let note: String?
            let note_hidden: Bool
            let visibility: String
            let event: ProfileEventRow
        }

        let rows: [Row] = try await client
            .from("wristbands")
            .select("id,score,serial,created_at,note,note_hidden,visibility,event:events(\(Event.selectColumns),category)")
            .eq("user_id", value: ownerID.uuidString)
            .execute()
            .value
        // PostgREST orders embedded resources, not parents, so sort here (date desc, serial desc).
        return rows
            .map { ProfileWristband(
                id: $0.id, score: $0.score, serial: $0.serial, event: $0.event.event, category: $0.event.category,
                note: ownerIsViewer ? $0.note : NoteVisibility.shown($0.note, hidden: $0.note_hidden),
                visibility: LogVisibility(rawValue: $0.visibility) ?? .friends
            ) }
            .sorted {
                $0.event.startsAt != $1.event.startsAt ? $0.event.startsAt > $1.event.startsAt : $0.serial > $1.serial
            }
    }

    func myFollowCounts() async throws -> FollowCounts {
        if LocalGuestReads.isActive(client) { return FollowCounts(followers: 0, following: 0) }
        let (client, userID) = try session()

        let followers = try await client
            .from("follows")
            .select("*", head: true, count: .exact)
            .eq("followee_id", value: userID.uuidString)
            .execute()
            .count
        let following = try await client
            .from("follows")
            .select("*", head: true, count: .exact)
            .eq("follower_id", value: userID.uuidString)
            .execute()
            .count
        return FollowCounts(followers: followers ?? 0, following: following ?? 0)
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw ProfileReaderError.notConfigured
        }
        return (client, userID)
    }
}

// MARK: - Preview reader

#if DEBUG
/// Canned reader for previews. `.loading` never returns; `.failing` always throws.
struct PreviewProfileReader: ProfileReader {
    enum Mode { case loaded, empty, loading, failing }
    var mode: Mode = .loaded

    func myProfile() async throws -> ProfileHeader {
        try await gate()
        return ProfileFixtures.header
    }

    func myWristbands() async throws -> [ProfileWristband] {
        try await gate()
        return mode == .empty ? [] : ProfileFixtures.wristbands()
    }

    func myFollowCounts() async throws -> FollowCounts {
        try await gate()
        return FollowCounts(followers: 86, following: 64)
    }

    private func gate() async throws {
        switch mode {
        case .loaded, .empty: break
        case .loading: try await Task.sleep(for: .seconds(3600))
        case .failing: throw ProfileReaderError.notConfigured
        }
    }
}

/// Canned deleter for previews. `fails` makes every delete throw.
struct PreviewWristbandDeleter: WristbandDeleter {
    var fails = false

    func delete(wristbandID: UUID) async throws {
        if fails { throw ProfileReaderError.notConfigured }
    }
}
#endif
