//
//  CityStore.swift
//  wristband
//
//  F9-04: reads and writes profiles.city for the caller. No migration: the column and the
//  "profiles update self" policy already exist.
//

import Foundation
import Supabase

enum CityStoreError: Error {
    case notConfigured
}

protocol CityStoring: Sendable {
    func load(userID: UUID) async throws -> String?
    func save(userID: UUID, city: String) async throws
}

struct SupabaseCityStore: CityStoring {

    let client: SupabaseClient?

    private struct CityRow: Decodable { let city: String? }
    private struct CityUpdate: Encodable { let city: String }

    func load(userID: UUID) async throws -> String? {
        guard let client else { throw CityStoreError.notConfigured }
        let rows: [CityRow] = try await client.from("profiles")
            .select("city")
            .eq("id", value: userID.uuidString.lowercased())
            .execute().value
        return rows.first?.city
    }

    func save(userID: UUID, city: String) async throws {
        guard let client else { throw CityStoreError.notConfigured }
        try await client.from("profiles")
            .update(CityUpdate(city: city))
            .eq("id", value: userID.uuidString.lowercased())
            .execute()
    }
}
