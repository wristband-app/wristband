//
//  WristbandPhotoRows.swift
//  wristband
//
//  DF-2b: read seam for `wristband_photos`. RLS decides which rows a viewer can see.
//

import Foundation
import Supabase

protocol WristbandPhotoRows: Sendable {
    /// The wristband's photos, ordered by position.
    func photos(wristbandID: UUID) async throws -> [WristbandPhoto]
}

/// DF-2c: write seam, separate so read-only stubs stay unchanged. RLS gates both calls.
protocol WristbandPhotoRowWriting: Sendable {
    func insert(wristbandID: UUID, ownerID: UUID, path: String, position: Int) async throws
    /// No-op for an empty list.
    func delete(photoIDs: [UUID]) async throws
}

struct SupabaseWristbandPhotoRows: WristbandPhotoRows, WristbandPhotoRowWriting {

    let client: SupabaseClient?

    func photos(wristbandID: UUID) async throws -> [WristbandPhoto] {
        guard let client else { throw WristbandPhotoError.notConfigured }
        return try await client
            .from("wristband_photos")
            .select("id,wristband_id,path,position")
            .eq("wristband_id", value: wristbandID.uuidString)
            .order("position", ascending: true)
            .execute()
            .value
    }
}

extension SupabaseWristbandPhotoRows {

    private struct NewRow: Encodable {
        let wristbandID: UUID
        let ownerID: UUID
        let path: String
        let position: Int

        enum CodingKeys: String, CodingKey {
            case path, position
            case wristbandID = "wristband_id"
            case ownerID = "owner_id"
        }
    }

    func insert(wristbandID: UUID, ownerID: UUID, path: String, position: Int) async throws {
        guard let client else { throw WristbandPhotoError.notConfigured }
        try await client
            .from("wristband_photos")
            .insert(NewRow(wristbandID: wristbandID, ownerID: ownerID, path: path, position: position))
            .execute()
    }

    func delete(photoIDs: [UUID]) async throws {
        guard !photoIDs.isEmpty else { return }
        guard let client else { throw WristbandPhotoError.notConfigured }
        try await client
            .from("wristband_photos")
            .delete()
            .in("id", values: photoIDs.map(\.uuidString))
            .execute()
    }
}
