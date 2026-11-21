//
//  ProfileWriter.swift
//  wristband
//
//  F9-02b: writes the caller's own profile row from the photo step.
//

import Foundation
import Supabase

protocol ProfileWriting: Sendable {
    /// One update of the caller's row; nil fields are omitted (encodeIfPresent), not nulled.
    func update(userID: UUID, displayName: String?, avatarPath: String?) async throws
}

struct SupabaseProfileWriter: ProfileWriting {

    let client: SupabaseClient?

    private struct Changes: Encodable {
        let display_name: String?
        let avatar_url: String?

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encodeIfPresent(display_name, forKey: .display_name)
            try container.encodeIfPresent(avatar_url, forKey: .avatar_url)
        }

        enum CodingKeys: String, CodingKey { case display_name, avatar_url }
    }

    func update(userID: UUID, displayName: String?, avatarPath: String?) async throws {
        guard let client else { throw AccountDeleterError.notConfigured }
        try await client
            .from("profiles")
            .update(Changes(display_name: displayName, avatar_url: avatarPath))
            .eq("id", value: userID.uuidString.lowercased())
            .execute()
    }
}
