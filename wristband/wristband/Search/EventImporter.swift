//
//  EventImporter.swift
//  wristband
//
//  Asks the `import-events` edge function to fetch real shows for a search (Ticketmaster for
//  upcoming, MusicBrainz for past) into `public.events`. EventsStore calls it when a search
//  comes back thin, then searches again. The function remembers each search for a day, so
//  repeating one is cheap.
//

import Foundation
import Supabase

protocol EventImporting: Sendable {
    /// Returns how many shows were added or refreshed (0 when the search ran recently).
    func importEvents(matching query: String) async throws -> Int
}

enum EventImportError: Error, Equatable {
    case notConfigured
}

struct SupabaseEventImporter: EventImporting {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    static var live: SupabaseEventImporter { .init(client: SupabaseClientProvider.shared) }

    func importEvents(matching query: String) async throws -> Int {
        // Signed-in only (the function verifies the JWT).
        guard let client, client.auth.currentUser != nil else { throw EventImportError.notConfigured }
        nonisolated struct Body: Encodable { let q: String }
        nonisolated struct Result: Decodable { let imported: Int }
        let result: Result = try await client.functions.invoke(
            "import-events",
            options: FunctionInvokeOptions(body: Body(q: query), timeoutInterval: 15)
        )
        return result.imported
    }
}
