//
//  SafetyClient.swift
//  wristband
//
//  Block and report (App Store Guideline 1.2). Data seam for `public.blocks`, `public.reports`
//  and `my_blocked_accounts()` (20261121130000_blocks_reports.sql). Blocking is enforced by RLS:
//  once blocked, neither person can see the other's profile, wristbands or notifications, and
//  follows in both directions are removed server-side.
//

import Foundation
import Supabase

// MARK: - Models

enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case spam, harassment, hate, sexual, violence, impersonation, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spam:          "Spam or scam"
        case .harassment:    "Harassment or bullying"
        case .hate:          "Hate speech or symbols"
        case .sexual:        "Nudity or sexual content"
        case .violence:      "Violence or threats"
        case .impersonation: "Pretending to be someone else"
        case .other:         "Something else"
        }
    }
}

/// Someone the signed-in user blocked (Settings → Blocked accounts).
nonisolated struct BlockedAccount: Decodable, Identifiable, Equatable, Sendable {
    let id: UUID
    let username: String?
    let displayName: String?
    let avatarPath: String?
    let blockedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, username
        case displayName = "display_name"
        case avatarPath = "avatar_url"
        case blockedAt = "blocked_at"
    }

    var name: String {
        if let displayName, !displayName.trimmingCharacters(in: .whitespaces).isEmpty { return displayName }
        return username.map { "@\($0)" } ?? "Someone"
    }
}

enum SafetyError: Error, Equatable {
    /// No Supabase client or no active session.
    case notConfigured
    /// More than 20 reports in a day (server limit).
    case rateLimited
}

// MARK: - Protocol

protocol SafetyClient: Sendable {
    /// Idempotent: blocking twice is success.
    func block(_ userID: UUID) async throws
    /// Idempotent: unblocking someone not blocked is success.
    func unblock(_ userID: UUID) async throws
    func blockedAccounts() async throws -> [BlockedAccount]
    func report(_ userID: UUID, wristbandID: UUID?, replyID: UUID?, reason: ReportReason, details: String?) async throws
}

// MARK: - Supabase implementation

struct SupabaseSafetyClient: SafetyClient {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    static var live: SupabaseSafetyClient { .init(client: SupabaseClientProvider.shared) }

    func block(_ userID: UUID) async throws {
        let (client, me) = try session()
        struct Row: Encodable {
            let blocker_id: UUID
            let blocked_id: UUID
        }
        do {
            _ = try await client.from("blocks").insert(Row(blocker_id: me, blocked_id: userID)).execute()
        } catch let error as PostgrestError where error.code == "23505" {
            return // already blocked
        }
    }

    func unblock(_ userID: UUID) async throws {
        let (client, me) = try session()
        _ = try await client
            .from("blocks")
            .delete()
            .eq("blocker_id", value: me.uuidString)
            .eq("blocked_id", value: userID.uuidString)
            .execute()
    }

    func blockedAccounts() async throws -> [BlockedAccount] {
        let (client, _) = try session()
        return try await client.rpc("my_blocked_accounts").execute().value
    }

    func report(_ userID: UUID, wristbandID: UUID?, replyID: UUID?, reason: ReportReason, details: String?) async throws {
        let (client, me) = try session()
        struct Row: Encodable {
            let reporter_id: UUID
            let reported_user_id: UUID
            let wristband_id: UUID?
            let reply_id: UUID?
            let reason: String
            let details: String?
        }
        let trimmed = details?.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            _ = try await client.from("reports").insert(Row(
                reporter_id: me,
                reported_user_id: userID,
                wristband_id: wristbandID,
                reply_id: replyID,
                reason: reason.rawValue,
                details: (trimmed?.isEmpty ?? true) ? nil : String(trimmed!.prefix(1000))
            )).execute()
        } catch let error as PostgrestError where error.code == "53400" {
            throw SafetyError.rateLimited
        }
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let me = client.auth.currentUser?.id else {
            throw SafetyError.notConfigured
        }
        return (client, me)
    }
}

// MARK: - Preview stub

#if DEBUG
struct PreviewSafetyClient: SafetyClient {

    enum Mode: Sendable { case loaded, empty, failing }

    var mode: Mode = .loaded

    init(_ mode: Mode = .loaded) { self.mode = mode }

    static let blocked: [BlockedAccount] = [
        BlockedAccount(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000B1")!, username: "spammy",
                       displayName: "Totally Real Promoter", avatarPath: nil, blockedAt: .now.addingTimeInterval(-86_400)),
        BlockedAccount(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!, username: "nina",
                       displayName: nil, avatarPath: nil, blockedAt: .now.addingTimeInterval(-3_600)),
    ]

    func block(_ userID: UUID) async throws { try await pause() }
    func unblock(_ userID: UUID) async throws { try await pause() }

    func blockedAccounts() async throws -> [BlockedAccount] {
        try await pause()
        return mode == .empty ? [] : Self.blocked
    }

    func report(_ userID: UUID, wristbandID: UUID?, replyID: UUID?, reason: ReportReason, details: String?) async throws {
        try await pause()
    }

    private func pause() async throws {
        try await Task.sleep(for: .milliseconds(300))
        if mode == .failing { throw SafetyError.notConfigured }
    }
}
#endif
