//
//  FriendProfileReader.swift
//  wristband
//
//  Protocol seam for Friend profile (F7-05). No migration: `profiles` select is open to
//  signed-in users, and another person's wristbands come through the existing
//  "wristbands select visible" policy (yours, everyone rows, friends rows if you follow them).
//

import Foundation
import Supabase

// MARK: - Protocol

protocol FriendProfileReader: Sendable {
    /// nil when there is no profiles row (deleted account).
    func profile(of userID: UUID) async throws -> FriendHeader?
    /// The owner's wristbands this user may see (RLS-filtered), newest first.
    func wristbands(of userID: UUID) async throws -> [ProfileWristband]
    /// Your own wristbands (same query as Profile).
    func myWristbands() async throws -> [ProfileWristband]
}

enum FriendProfileReaderError: Error, Equatable {
    case notConfigured
}

// MARK: - Supabase implementation

struct SupabaseFriendProfileReader: FriendProfileReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    /// The reader the app uses.
    static var live: SupabaseFriendProfileReader {
        SupabaseFriendProfileReader(client: SupabaseClientProvider.shared)
    }

    func profile(of userID: UUID) async throws -> FriendHeader? {
        let client = try signedInClient()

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
        return rows.first.map {
            FriendHeader(userID: $0.id, username: $0.username, displayName: $0.display_name, city: $0.city,
                         avatarURL: AvatarStorage.publicURL(path: $0.avatar_url))
        }
    }

    func wristbands(of userID: UUID) async throws -> [ProfileWristband] {
        try await SupabaseProfileReader.wristbands(client: try signedInClient(), ownerID: userID, ownerIsViewer: false)
    }

    func myWristbands() async throws -> [ProfileWristband] {
        try await SupabaseProfileReader(client: try signedInClient()).myWristbands()
    }

    private func signedInClient() throws -> SupabaseClient {
        guard let client, client.auth.currentUser != nil else { throw FriendProfileReaderError.notConfigured }
        return client
    }
}

// MARK: - Preview reader

#if DEBUG
/// Canned reader for previews. `.loading` never returns; `.failing` always throws.
struct PreviewFriendProfileReader: FriendProfileReader {
    enum Mode { case loaded, noCommon, empty, loading, failing, notFound }
    var mode: Mode = .loaded

    func profile(of userID: UUID) async throws -> FriendHeader? {
        try await gate()
        return mode == .notFound ? nil : FriendFixtures.header
    }

    func wristbands(of userID: UUID) async throws -> [ProfileWristband] {
        try await gate()
        return mode == .empty ? [] : FriendFixtures.wristbands()
    }

    func myWristbands() async throws -> [ProfileWristband] {
        try await gate()
        return mode == .noCommon ? [] : ProfileFixtures.wristbands()
    }

    private func gate() async throws {
        switch mode {
        case .loaded, .noCommon, .empty, .notFound: break
        case .loading: try await Task.sleep(for: .seconds(3600))
        case .failing: throw FriendProfileReaderError.notConfigured
        }
    }
}
#endif
