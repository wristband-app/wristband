//
//  CompanionStore.swift
//  wristband
//
//  "Who were you with?" Saving someone invites them (the database sends it). Only the wristband's
//  owner can read the list, and it shows people once they accept or collect the show themselves.
//

import Foundation
import Supabase

protocol CompanionStoring: Sendable {
    /// People you follow, and who is already picked for this show.
    /// Throws while the table doesn't exist on the server; the picker then stays hidden.
    func options(eventID: UUID) async throws -> (people: [PersonResult], picked: Set<UUID>)
    /// Only people who accepted or collected the show too.
    func companions(eventID: UUID) async throws -> [PersonResult]
    func save(_ ids: Set<UUID>, eventID: UUID) async throws
}

struct SupabaseCompanionStore: CompanionStoring {

    let client: SupabaseClient?

    static var live: SupabaseCompanionStore { SupabaseCompanionStore(client: SupabaseClientProvider.shared) }

    func options(eventID: UUID) async throws -> (people: [PersonResult], picked: Set<UUID>) {
        let (client, userID) = try session()
        async let people = SupabaseProfileConnectionsStore(client: client).loadFollowing(userID: userID)
        let picked = try await picked(eventID: eventID)
        return (try await people, picked)
    }

    func companions(eventID: UUID) async throws -> [PersonResult] {
        let (client, _) = try session()
        let ids = try await picked(eventID: eventID, acceptedOnly: true)
        return try await SupabaseProfileConnectionsStore(client: client).fetchProfiles(ids: Array(ids), client: client)
    }

    func save(_ ids: Set<UUID>, eventID: UUID) async throws {
        struct Band: Decodable { let id: UUID }
        struct NewRow: Encodable { let wristband_id: UUID; let companion_id: UUID }
        let (client, userID) = try session()
        let current = try await picked(eventID: eventID)
        guard current != ids else { return }
        let band: Band = try await client.from("wristbands").select("id")
            .eq("user_id", value: userID.uuidString)
            .eq("event_id", value: eventID.uuidString)
            .single().execute().value
        let removed = current.subtracting(ids), added = ids.subtracting(current)
        if !removed.isEmpty {
            try await client.from("wristband_companions").delete()
                .eq("wristband_id", value: band.id.uuidString)
                .in("companion_id", values: removed.map(\.uuidString))
                .execute()
        }
        if !added.isEmpty {
            try await client.from("wristband_companions")
                .insert(added.map { NewRow(wristband_id: band.id, companion_id: $0) })
                .execute()
        }
    }

    /// RLS returns only rows on the user's own wristbands.
    private func picked(eventID: UUID, acceptedOnly: Bool = false) async throws -> Set<UUID> {
        struct Row: Decodable { let companion_id: UUID }
        let (client, _) = try session()
        var query = client.from("wristband_companions")
            .select("companion_id,wristbands!inner(event_id)")
            .eq("wristbands.event_id", value: eventID.uuidString)
        if acceptedOnly { query = query.not("accepted_at", operator: .is, value: "null") }
        let rows: [Row] = try await query.execute().value
        return Set(rows.map(\.companion_id))
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let userID = client.auth.currentUser?.id else { throw WristbandWriterError.notConfigured }
        return (client, userID)
    }
}
