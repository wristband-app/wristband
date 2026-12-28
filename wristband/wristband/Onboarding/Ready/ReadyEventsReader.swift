//
//  ReadyEventsReader.swift
//  wristband
//
//  Protocol seam for the Ready step (F9-07). No migration: every read is a select the existing
//  RLS already allows (own profile, events, wristbands). Only this file imports Supabase here.
//

import Foundation
import OSLog
import Supabase

nonisolated private let logger = Logger(subsystem: "com.wristband.wristband", category: "ReadyEvents")

protocol ReadyEventsReader: Sendable {
    func profile() async throws -> ReadyProfile
    /// Events with `starts_at` in `[start, end)`, newest first. `city` filters `venue_city` case-insensitively.
    func pastEvents(from start: Date, to end: Date, city: String?, limit: Int) async throws -> [Event]
    /// Events the viewer already has a wristband for.
    func myLoggedEventIDs() async throws -> Set<UUID>
    /// Whether the viewer saved a show or said they're going to one.
    func hasPlans() async throws -> Bool
}

extension ReadyEventsReader {
    /// Past shows to ask about: the viewer's city first, without ones in `excluding` or already logged.
    func offer(excluding offered: Set<UUID> = [], now: Date) async throws -> [Event] {
        let city: String?
        do { city = try await profile().city?.trimmingCharacters(in: .whitespacesAndNewlines) } catch {
            logger.error("profile read failed: \(error.localizedDescription, privacy: .public)")
            city = nil
        }
        let start = Calendar.current.date(byAdding: .day, value: -ReadyModel.lookbackDays, to: now)
            ?? now.addingTimeInterval(-Double(ReadyModel.lookbackDays) * 86_400)
        let limit = ReadyModel.queryLimit
        async let local: [Event] = (city?.isEmpty == false)
            ? pastEvents(from: start, to: now, city: city, limit: limit) : []
        async let anywhere = pastEvents(from: start, to: now, city: nil, limit: limit)
        // Must succeed: collecting a show you already have would blank its rating and note.
        async let logged = myLoggedEventIDs()
        return ReadyModel.pick(local: try await local, anywhere: try await anywhere,
                               logged: try await logged.union(offered))
    }
}

enum ReadyEventsReaderError: Error, Equatable {
    case notConfigured
}

private let iso8601: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
}()

struct SupabaseReadyEventsReader: ReadyEventsReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    static var live: SupabaseReadyEventsReader {
        SupabaseReadyEventsReader(client: SupabaseClientProvider.shared)
    }

    func profile() async throws -> ReadyProfile {
        let (client, userID) = try session()
        struct Row: Decodable { let city: String? }
        let rows: [Row] = try await client
            .from("profiles")
            .select("city")
            .eq("id", value: userID.uuidString)
            .execute()
            .value
        return ReadyProfile(city: rows.first?.city)
    }

    func pastEvents(from start: Date, to end: Date, city: String?, limit: Int) async throws -> [Event] {
        let (client, _) = try session()
        var query = client
            .from("events")
            .select(Event.selectColumns)
            .gte("starts_at", value: iso8601.string(from: start))
            .lt("starts_at", value: iso8601.string(from: end))
        if let city {
            query = query.ilike("venue_city", pattern: city.escapedForLike)
        }
        return try await query
            .order("starts_at", ascending: false, nullsFirst: true) // Match events_starts_at_idx (DESC NULLS FIRST).
            .limit(limit)
            .execute()
            .value
    }

    func myLoggedEventIDs() async throws -> Set<UUID> {
        let (client, userID) = try session()
        struct Row: Decodable { let event_id: UUID }
        // The user_id filter is required: RLS also returns other people's visible wristbands.
        let rows: [Row] = try await client
            .from("wristbands")
            .select("event_id")
            .eq("user_id", value: userID.uuidString)
            .execute()
            .value
        return Set(rows.map(\.event_id))
    }

    func hasPlans() async throws -> Bool {
        let (client, userID) = try session()
        struct Row: Decodable { let event_id: UUID }
        async let saved: [Row] = client.from("saved_events")
            .select("event_id").eq("user_id", value: userID.uuidString).limit(1).execute().value
        async let going: [Row] = client.from("event_rsvps")
            .select("event_id").eq("user_id", value: userID.uuidString).eq("status", value: "going").limit(1).execute().value
        let (savedRows, goingRows) = try await (saved, going)
        return !savedRows.isEmpty || !goingRows.isEmpty
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw ReadyEventsReaderError.notConfigured
        }
        return (client, userID)
    }
}

#if DEBUG
/// Previews: fixed data, no network.
struct PreviewReadyEventsReader: ReadyEventsReader {
    var profile = ReadyProfile(city: nil)
    var events: [Event] = []
    var fails = false
    var isLoading = false

    func profile() async throws -> ReadyProfile {
        if isLoading { try await Task.sleep(for: .seconds(3600)) }
        return profile
    }
    func pastEvents(from start: Date, to end: Date, city: String?, limit: Int) async throws -> [Event] {
        if isLoading { try await Task.sleep(for: .seconds(3600)) }
        if fails { throw ReadyEventsReaderError.notConfigured }
        return events
    }
    func myLoggedEventIDs() async throws -> Set<UUID> { [] }
    func hasPlans() async throws -> Bool { false }
}
#endif
