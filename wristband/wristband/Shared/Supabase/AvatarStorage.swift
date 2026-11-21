//
//  AvatarStorage.swift
//  wristband
//
//  F9-02b: seam for the public `avatars` Storage bucket. Objects live at
//  `<lowercased uid>/<unix-ms>.jpg`; `profiles.avatar_url` stores that path, not a URL.
//

import Foundation
import Supabase

// MARK: - AvatarStoring

protocol AvatarStoring: Sendable {
    /// Uploads to avatars/<uid>/<unix-ms>.jpg (cacheControl 31536000, image/jpeg, upsert false). Returns the path.
    func upload(_ jpeg: Data, for userID: UUID) async throws -> String
    /// Removes every object under <uid>/ except `keeping`. Missing bucket = nothing to remove.
    func removeAll(for userID: UUID, keeping: String?) async throws
}

// MARK: - AvatarStorage

enum AvatarStorage {
    nonisolated static let bucket = "avatars"

    /// Lowercased: `auth.uid()::text` is lowercase, Swift's `uuidString` is not.
    nonisolated static func objectPath(userID: UUID, now: Date) -> String {
        "\(userID.uuidString.lowercased())/\(Int(now.timeIntervalSince1970 * 1000)).jpg"
    }

    nonisolated static func isValidPath(_ path: String) -> Bool {
        path.wholeMatch(of: /[0-9a-f-]{36}\/[0-9]+\.jpg/) != nil
    }

    /// nil unless `path` has the avatar shape, so a tampered value never becomes a foreign URL.
    nonisolated static func publicURL(path: String?, base: URL) -> URL? {
        guard let path, isValidPath(path) else { return nil }
        return base.appendingPathComponent("storage/v1/object/public/\(bucket)/\(path)")
    }

    /// `publicURL(path:base:)` against the app's Supabase project.
    nonisolated static func publicURL(path: String?) -> URL? {
        SupabaseClientProvider.projectURL.flatMap { publicURL(path: path, base: $0) }
    }

    /// Hosted project before the migration: the bucket does not exist yet.
    nonisolated static func isMissingBucket(_ error: any Error) -> Bool {
        guard let storageError = error as? StorageError else { return false }
        return storageError.error == "Bucket not found"
    }
}

// MARK: - SupabaseAvatarStore

struct SupabaseAvatarStore: AvatarStoring {

    let client: SupabaseClient?

    func upload(_ jpeg: Data, for userID: UUID) async throws -> String {
        guard let client else { throw AccountDeleterError.notConfigured }
        let path = AvatarStorage.objectPath(userID: userID, now: Date())
        try await client.storage.from(AvatarStorage.bucket).upload(
            path,
            data: jpeg,
            options: FileOptions(cacheControl: "31536000", contentType: "image/jpeg", upsert: false)
        )
        return path
    }

    func removeAll(for userID: UUID, keeping: String?) async throws {
        guard let client else { throw AccountDeleterError.notConfigured }
        let folder = userID.uuidString.lowercased()
        let bucket = client.storage.from(AvatarStorage.bucket)
        do {
            // shortcut: one list page (default limit 100); avatars are unique per upload and pruned, so far fewer exist.
            let objects = try await bucket.list(path: folder)
            var paths: [String] = []
            for object in objects {
                let path = "\(folder)/\(object.name)"
                if path != keeping { paths.append(path) }
            }
            guard !paths.isEmpty else { return }
            _ = try await bucket.remove(paths: paths)
        } catch where AvatarStorage.isMissingBucket(error) {
            return
        }
    }
}
