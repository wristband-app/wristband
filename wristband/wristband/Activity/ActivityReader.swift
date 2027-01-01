//
//  ActivityReader.swift
//  wristband
//
//  Protocol seam for Activity (F7-04). `SupabaseActivityReader` is the live conformance; inject
//  a stub in tests. Reads and updates `read_at` on `public.notifications` (RLS: own rows only).
//
//  Only this file imports the Supabase SDK within the Activity feature.
//

import Foundation
import Supabase

// MARK: - Protocol

protocol ActivityReader: Sendable {
    /// The viewer's newest visible notifications, newest first.
    func recent(limit: Int) async throws -> [ActivityItem]
    /// How many visible notifications have no `read_at`.
    func unreadCount() async throws -> Int
    /// Sets `read_at = now()` on `ids`, and on every unread row older than `olderThan` when given.
    func markRead(ids: [UUID], olderThan: Date?) async throws
    /// Yes confirms the viewer went. No takes them off the inviter's wristband.
    func answerInvite(wristbandID: UUID, accept: Bool) async throws
}

/// Thrown when there is no Supabase client or no signed-in session.
enum ActivityReaderError: Error, Equatable {
    case notConfigured
}

private let iso8601WithFractions: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
}()

// MARK: - Supabase implementation

struct SupabaseActivityReader: ActivityReader {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    /// The reader the app uses.
    static var live: SupabaseActivityReader {
        SupabaseActivityReader(client: SupabaseClientProvider.shared)
    }

    func recent(limit: Int) async throws -> [ActivityItem] {
        let (client, userID) = try session()
        // The FK hint is required: notifications has two foreign keys to profiles.
        let rows: [ActivityNotificationRow] = try await client
            .from("notifications")
            .select("id,kind,read_at,created_at,actor_id,wristband_id,actor:profiles!notifications_actor_id_fkey(id,username,display_name,avatar_url),wristband:wristbands(id,score,event:events(\(Event.selectColumns)))")
            .eq("user_id", value: userID.uuidString)
            .in("kind", values: ActivityKind.knownRawValues)
            .order("created_at", ascending: false)
            .limit(limit)
            .execute()
            .value
        var invites: [ShowInvite] = []
        var events: [Event] = []
        if rows.contains(where: { $0.kind == ActivityKind.showInvite.rawValue }) {
            let shown = Set(rows.compactMap(\.wristbandID))
            let all: [ShowInvite] = try await client.rpc("show_invites").execute().value
            invites = all.filter { shown.contains($0.wristbandID) }
            events = try await client.from("events").select(Event.selectColumns)
                .in("id", values: Set(invites.map(\.eventID.uuidString)).sorted()).execute().value
        }
        return rows.compactMap {
            $0.item(avatarBase: SupabaseClientProvider.projectURL, invites: invites, events: events)
        }
    }

    func unreadCount() async throws -> Int {
        let (client, userID) = try session()
        let count = try await client
            .from("notifications")
            .select("*", head: true, count: .exact)
            .eq("user_id", value: userID.uuidString)
            .in("kind", values: ActivityKind.knownRawValues)
            .is("read_at", value: nil)
            .execute()
            .count
        return count ?? 0
    }

    func markRead(ids: [UUID], olderThan: Date?) async throws {
        let (client, userID) = try session()
        let readAt = ["read_at": iso8601WithFractions.string(from: Date())]
        if !ids.isEmpty {
            try await client
                .from("notifications")
                .update(readAt)
                .in("id", values: ids.map(\.uuidString))
                .is("read_at", value: nil)
                .execute()
        }
        if let olderThan {
            try await client
                .from("notifications")
                .update(readAt)
                .eq("user_id", value: userID.uuidString)
                .lt("created_at", value: iso8601WithFractions.string(from: olderThan))
                .is("read_at", value: nil)
                .execute()
        }
    }

    func answerInvite(wristbandID: UUID, accept: Bool) async throws {
        struct Params: Encodable { let p_wristband_id: UUID; let p_accept: Bool }
        let (client, _) = try session()
        try await client.rpc("answer_show_invite", params: Params(p_wristband_id: wristbandID, p_accept: accept)).execute()
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw ActivityReaderError.notConfigured
        }
        return (client, userID)
    }
}

// MARK: - Preview reader

#if DEBUG
/// Canned reader for previews. `.loading` never returns; `.failing` always throws.
struct PreviewActivityReader: ActivityReader {
    enum Mode { case loaded, empty, loading, failing, unread(Int) }
    var mode: Mode = .loaded

    func recent(limit: Int) async throws -> [ActivityItem] {
        try await gate()
        if case .empty = mode { return [] }
        return [ActivityFixtures.invite()] + ActivityFixtures.items()
    }

    func unreadCount() async throws -> Int {
        try await gate()
        if case .unread(let count) = mode { return count }
        return 0
    }

    func markRead(ids: [UUID], olderThan: Date?) async throws {}

    func answerInvite(wristbandID: UUID, accept: Bool) async throws { try await gate() }

    private func gate() async throws {
        switch mode {
        case .loading: try await Task.sleep(for: .seconds(3600))
        case .failing: throw ActivityReaderError.notConfigured
        default: break
        }
    }
}
#endif
