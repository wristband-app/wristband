//
//  ShowAdder.swift
//  wristband
//
//  Adds a past show we don't have (`add_show` RPC). The server returns the existing show when it
//  already has that night, so callers always get one they can log.
//

import Foundation
import Supabase

nonisolated struct NewShow: Equatable, Sendable {
    let name: String
    let venue: String
    let city: String
    /// Calendar day where the show happened, "yyyy-MM-dd".
    let day: String
}

enum ShowAdderError: Error, Equatable {
    /// No `Config.xcconfig`, or nobody is signed in.
    case notConfigured
    /// The server's word filter turned it down.
    case objectionable
    /// Too many shows added today.
    case dailyLimit
}

protocol ShowAdder: Sendable {
    func add(_ show: NewShow) async throws -> Event
}

struct SupabaseShowAdder: ShowAdder {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func add(_ show: NewShow) async throws -> Event {
        guard let client, client.auth.currentUser != nil else { throw ShowAdderError.notConfigured }
        struct Params: Encodable {
            let p_name: String
            let p_venue: String
            let p_city: String
            let p_date: String
        }
        do {
            return try await client
                .rpc("add_show", params: Params(p_name: show.name, p_venue: show.venue, p_city: show.city, p_date: show.day))
                .select(Event.selectColumns)
                .single()
                .execute()
                .value
        } catch let error as PostgrestError where isObjectionableContentError(error) {
            throw ShowAdderError.objectionable
        } catch let error as PostgrestError where error.message.contains("show_limit") {
            throw ShowAdderError.dailyLimit
        }
    }
}
