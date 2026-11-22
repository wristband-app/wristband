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

struct SupabaseWristbandPhotoRows: WristbandPhotoRows {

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
