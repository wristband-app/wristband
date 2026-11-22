//
//  WristbandPhotoStorage.swift
//  wristband
//
//  DF-2b: seam for the private `wristband-photos` Storage bucket. Objects live at
//  `<lowercased uid>/<lowercased wristband id>_<unix-ms>.jpg`. Reads are authenticated downloads,
//  so the storage policy (which delegates to `wristband_photos` RLS) runs on every fetch.
//

import Foundation
import Supabase

// MARK: - Model

/// One photo row. Reused by the DF-4 feed, which embeds `wristband_photos(...)`.
struct WristbandPhoto: Decodable, Sendable, Equatable, Identifiable {
    let id: UUID
    let wristbandID: UUID
    let path: String
    let position: Int

    enum CodingKeys: String, CodingKey {
        case id, path, position
        case wristbandID = "wristband_id"
    }
}

// MARK: - Errors

enum WristbandPhotoError: Error, Equatable {
    case notConfigured
    case invalidPath
    /// A cleanup pass removed nothing, or the pass cap was hit, so the folder never emptied.
    case cleanupStalled
}

// MARK: - Paths

nonisolated enum WristbandPhotoPaths {
    static let bucket = "wristband-photos"

    static func objectPath(ownerID: UUID, wristbandID: UUID, now: Date, index: Int) -> String {
        let milliseconds = Int(now.timeIntervalSince1970 * 1000) + index
        return "\(ownerID.uuidString.lowercased())/\(wristbandID.uuidString.lowercased())_\(milliseconds).jpg"
    }

    static func isValid(_ path: String) -> Bool {
        path.wholeMatch(of: /[0-9a-f-]{36}\/[0-9a-f-]{36}_[0-9]+\.jpg/) != nil
    }

    static func isMissingBucket(_ error: any Error) -> Bool {
        AvatarStorage.isMissingBucket(error)
    }
}

// MARK: - Protocol

protocol WristbandPhotoStoring: Sendable {
    /// Uploads to wristband-photos/<uid>/<wid>_<unix-ms + index>.jpg (image/jpeg, upsert false). Returns the path.
    func upload(_ jpeg: Data, ownerID: UUID, wristbandID: UUID, index: Int) async throws -> String
    /// Authenticated download: the viewer's JWT is checked against the storage policy.
    func download(path: String) async throws -> Data
    func remove(paths: [String]) async throws
    /// Removes the objects of one wristband. Missing bucket = nothing to remove.
    func removeAll(ownerID: UUID, wristbandID: UUID) async throws
    /// Removes every object under <uid>/ in pages. Missing bucket = nothing to remove.
    func removeAll(ownerID: UUID) async throws
}

// MARK: - Paged folder removal

nonisolated enum WristbandPhotoFolderCleanup {
    static let pageLimit = 1000
    static let passCap = 20

    /// Lists a page, removes it, repeats until the list is empty. Throws instead of spinning when
    /// a pass removes nothing or the cap is reached.
    static func removeAll(
        list: () async throws -> [String],
        remove: ([String]) async throws -> Int
    ) async throws {
        for _ in 0..<passCap {
            let paths = try await list()
            if paths.isEmpty { return }
            guard try await remove(paths) > 0 else { throw WristbandPhotoError.cleanupStalled }
        }
        throw WristbandPhotoError.cleanupStalled
    }
}

// MARK: - SupabaseWristbandPhotoStore

struct SupabaseWristbandPhotoStore: WristbandPhotoStoring {

    let client: SupabaseClient?

    private func bucket() throws -> StorageFileApi {
        guard let client else { throw WristbandPhotoError.notConfigured }
        return client.storage.from(WristbandPhotoPaths.bucket)
    }

    func upload(_ jpeg: Data, ownerID: UUID, wristbandID: UUID, index: Int) async throws -> String {
        let path = WristbandPhotoPaths.objectPath(ownerID: ownerID, wristbandID: wristbandID, now: Date(), index: index)
        try await bucket().upload(
            path,
            data: jpeg,
            options: FileOptions(cacheControl: "31536000", contentType: "image/jpeg", upsert: false)
        )
        return path
    }

    func download(path: String) async throws -> Data {
        guard WristbandPhotoPaths.isValid(path) else { throw WristbandPhotoError.invalidPath }
        return try await bucket().download(path: path)
    }

    func remove(paths: [String]) async throws {
        guard !paths.isEmpty else { return }
        _ = try await bucket().remove(paths: paths)
    }

    func removeAll(ownerID: UUID, wristbandID: UUID) async throws {
        let bucket = try bucket()
        let folder = ownerID.uuidString.lowercased()
        do {
            let objects = try await bucket.list(path: folder, options: SearchOptions(limit: WristbandPhotoFolderCleanup.pageLimit, search: "\(wristbandID.uuidString.lowercased())_"))
            let paths = objects.map { "\(folder)/\($0.name)" }
            guard !paths.isEmpty else { return }
            _ = try await bucket.remove(paths: paths)
        } catch where WristbandPhotoPaths.isMissingBucket(error) {
            return
        }
    }

    func removeAll(ownerID: UUID) async throws {
        let bucket = try bucket()
        let folder = ownerID.uuidString.lowercased()
        do {
            try await WristbandPhotoFolderCleanup.removeAll(
                list: {
                    try await bucket.list(path: folder, options: SearchOptions(limit: WristbandPhotoFolderCleanup.pageLimit))
                        .map { "\(folder)/\($0.name)" }
                },
                remove: { try await bucket.remove(paths: $0).count }
            )
        } catch where WristbandPhotoPaths.isMissingBucket(error) {
            return
        }
    }
}
