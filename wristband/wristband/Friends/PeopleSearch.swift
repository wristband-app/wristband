//
//  PeopleSearch.swift
//  wristband
//
//  F9-05: people search over `profiles` (readable by every authenticated user, so no migration).
//  View models talk to `PeopleSearching`; only `SupabasePeopleSearch` imports Supabase.
//

import Foundation
import Supabase

struct PersonResult: Identifiable, Hashable, Sendable {
    let id: UUID
    let username: String
    let displayName: String?
    let avatarURL: URL?
    let city: String?

    var name: String {
        let trimmed = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? username : trimmed
    }

    var initials: String {
        name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    /// "@username", plus " · city" when a city is set.
    var subtitle: String {
        guard let city = city?.trimmingCharacters(in: .whitespacesAndNewlines), !city.isEmpty else { return "@\(username)" }
        return "@\(username) · \(city)"
    }

    var friendRef: FriendRef { FriendRef(id: id, displayName: displayName, username: username, avatarURL: avatarURL) }
}

protocol PeopleSearching: Sendable {
    func search(_ term: String, excluding me: UUID, limit: Int) async throws -> [PersonResult]
    func nearby(city: String, excluding me: UUID, limit: Int) async throws -> [PersonResult]
    func myCity(_ me: UUID) async throws -> String?
}

enum PeopleSearchError: Error { case notConfigured }

/// Pure query building and ranking, unit-tested.
enum PeopleSearchQuery {
    static let minimumLength = 2
    static let maximumLength = 40
    /// Rows fetched so client ranking has candidates beyond the shown limit.
    static let candidateLimit = 30

    /// Trims, drops one leading "@", removes characters that are PostgREST filter syntax
    /// (`,` `(` `)` `"` `*`), caps at 40. Nil when shorter than 2.
    static func term(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("@") { text.removeFirst() }
        text.removeAll { ",()\"*".contains($0) }
        text = String(text.prefix(maximumLength)).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count >= minimumLength ? text : nil
    }

    /// The `or=` body. The pattern is LIKE-escaped, then backslashes are doubled for the quoted value.
    static func orFilter(_ term: String) -> String {
        let pattern = "%" + term.escapedForLike.replacingOccurrences(of: "\\", with: "\\\\") + "%"
        return "username.ilike.\"\(pattern)\",display_name.ilike.\"\(pattern)\""
    }

    /// Exact username, username prefix, display-name word prefix, then any match; ties by username.
    static func ranked(_ rows: [PersonResult], term: String) -> [PersonResult] {
        let needle = term.lowercased()
        func tier(_ row: PersonResult) -> Int {
            let username = row.username.lowercased()
            if username == needle { return 0 }
            if username.hasPrefix(needle) { return 1 }
            let words = (row.displayName ?? "").lowercased().split(separator: " ")
            if words.contains(where: { $0.hasPrefix(needle) }) { return 2 }
            return 3
        }
        return rows.sorted { (tier($0), $0.username) < (tier($1), $1.username) }
    }
}

struct SupabasePeopleSearch: PeopleSearching {

    let client: SupabaseClient?

    private struct Row: Decodable {
        let id: UUID
        let username: String?
        let display_name: String?
        let avatar_url: String?
        let city: String?

        var person: PersonResult? {
            guard let username else { return nil }
            return PersonResult(id: id, username: username, displayName: display_name,
                                avatarURL: AvatarStorage.publicURL(path: avatar_url), city: city)
        }
    }

    private static let columns = "id,username,display_name,avatar_url,city"

    func search(_ term: String, excluding me: UUID, limit: Int) async throws -> [PersonResult] {
        guard let client else { throw PeopleSearchError.notConfigured }
        let rows: [Row] = try await client.from("profiles")
            .select(Self.columns)
            .or(PeopleSearchQuery.orFilter(term))
            .neq("id", value: me.uuidString.lowercased())
            .not("username", operator: .is, value: "null")
            .limit(PeopleSearchQuery.candidateLimit)
            .execute().value
        let people = rows.compactMap(\.person).filter { $0.id != me }
        return Array(PeopleSearchQuery.ranked(people, term: term).prefix(limit))
    }

    func nearby(city: String, excluding me: UUID, limit: Int) async throws -> [PersonResult] {
        guard let client else { throw PeopleSearchError.notConfigured }
        let rows: [Row] = try await client.from("profiles")
            .select(Self.columns)
            .ilike("city", pattern: city.escapedForLike)
            .neq("id", value: me.uuidString.lowercased())
            .not("username", operator: .is, value: "null")
            .order("username")
            .limit(limit)
            .execute().value
        return rows.compactMap(\.person).filter { $0.id != me }
    }

    func myCity(_ me: UUID) async throws -> String? {
        guard let client else { throw PeopleSearchError.notConfigured }
        let rows: [Row] = try await client.from("profiles")
            .select(Self.columns)
            .eq("id", value: me.uuidString.lowercased())
            .execute().value
        return rows.first?.city
    }
}

#if DEBUG
/// Offline stand-in for previews.
struct PreviewPeopleSearch: PeopleSearching {
    enum Mode: Sendable { case loaded, empty, failing }
    var mode: Mode = .loaded

    static let people = [
        PersonResult(id: PreviewFollowsClient.maya, username: "mayar", displayName: "Maya Rao", avatarURL: nil, city: "Edmonton"),
        PersonResult(id: PreviewFollowsClient.dev, username: "devp", displayName: "Dev Patel", avatarURL: nil, city: "Edmonton"),
        PersonResult(id: PreviewFollowsClient.nina, username: "ninak", displayName: "Nina Kaur", avatarURL: nil, city: nil),
        PersonResult(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A4")!, username: "sam", displayName: nil, avatarURL: nil, city: "Edmonton"),
    ]

    func search(_ term: String, excluding me: UUID, limit: Int) async throws -> [PersonResult] {
        switch mode {
        case .failing: throw PeopleSearchError.notConfigured
        case .empty: return []
        case .loaded: return Self.people
        }
    }
    func nearby(city: String, excluding me: UUID, limit: Int) async throws -> [PersonResult] { mode == .empty ? [] : Self.people }
    func myCity(_ me: UUID) async throws -> String? { "Edmonton" }
}
#endif
