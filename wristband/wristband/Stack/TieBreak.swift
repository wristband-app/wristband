//
//  TieBreak.swift
//  wristband
//
//  Settling two shows with the same score: which pair to ask about, and where the answer
//  puts them. Scores never change. Design: design/v8/Versus.dc.html.
//

import Foundation
import Supabase

enum TieBreak: Hashable, Sendable {
    /// The server doesn't have the column yet, or this isn't your own stack.
    case unavailable
    case open
    case placed(Double)
}

extension ProfileWristband {
    /// Compared between equal scores. An unsettled show uses its date, so one answer moves one show.
    var tieKey: Double {
        if case .placed(let key) = tieBreak { key } else { event.startsAt.timeIntervalSince1970 }
    }
}

/// Two neighbours in the ranking with the same score that nobody has decided on.
struct TiePair: Identifiable, Equatable {
    /// The show being placed.
    let challenger: ProfileWristband
    let holder: ProfileWristband

    var id: UUID { challenger.id }
    var score: Int { challenger.score ?? 0 }
}

enum TieBreaker {

    /// The best-ranked undecided pair, or the one that involves the show just collected.
    static func next(in items: [ProfileWristband], for eventID: UUID? = nil) -> TiePair? {
        let ranked = WristbandRanking.ranked(items)
        for (upper, lower) in zip(ranked, ranked.dropFirst())
        where upper.score != nil && upper.score == lower.score && upper.tieBreak == .open && lower.tieBreak == .open {
            guard let eventID else { return TiePair(challenger: upper, holder: lower) }
            if upper.event.id == eventID { return TiePair(challenger: upper, holder: lower) }
            if lower.event.id == eventID { return TiePair(challenger: lower, holder: upper) }
        }
        return nil
    }

    /// The challenger, placed directly above or below the holder. `winner` nil keeps today's order.
    static func settled(_ pair: TiePair, winner: UUID?, in items: [ProfileWristband]) -> ProfileWristband {
        var challenger = pair.challenger
        let mine = challenger.tieKey, theirs = pair.holder.tieKey
        let others = items.filter { $0.score == challenger.score && $0.id != challenger.id && $0.id != pair.holder.id }
        let wins = winner == challenger.id
        let key: Double
        if winner == nil || (wins ? mine > theirs : mine < theirs) {
            key = mine
        } else if wins {
            key = others.map(\.tieKey).filter { $0 > theirs }.min().map { ($0 + theirs) / 2 } ?? theirs + 1
        } else {
            key = others.map(\.tieKey).filter { $0 < theirs }.max().map { ($0 + theirs) / 2 } ?? theirs - 1
        }
        challenger.tieBreak = .placed(key)
        return challenger
    }

    /// "Night Fever goes in at number 2." / "Folk Fest holds number 2. Night Fever is number 3."
    static func line(_ pair: TiePair, winner: UUID?, in items: [ProfileWristband]) -> String {
        guard let winner else { return "Tap one." }
        let result = settled(pair, winner: winner, in: items)
        let after = items.map { $0.id == result.id ? result : $0 }
        let place = { (id: UUID) in WristbandRanking.rank(of: id, in: after)?.position ?? 0 }
        let mine = place(pair.challenger.id)
        return winner == pair.challenger.id
            ? "\(pair.challenger.event.name) goes in at number \(mine)."
            : "\(pair.holder.event.name) holds number \(place(pair.holder.id)). \(pair.challenger.event.name) is number \(mine)."
    }
}

// MARK: - Server

protocol TieBreakWriting: Sendable {
    func place(wristbandID: UUID, at order: Double) async throws
}

struct SupabaseTieBreakWriter: TieBreakWriting {

    let client: SupabaseClient?

    static var live: SupabaseTieBreakWriter { SupabaseTieBreakWriter(client: SupabaseClientProvider.shared) }

    /// Settled shows by wristband id. Throws while the column doesn't exist on the server.
    func placed() async throws -> [UUID: Double] {
        struct Row: Decodable { let id: UUID; let tie_order: Double }
        let (client, userID) = try session()
        let rows: [Row] = try await client.from("wristbands").select("id,tie_order")
            .eq("user_id", value: userID.uuidString)
            .not("tie_order", operator: .is, value: "null")
            .execute().value
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0.tie_order) })
    }

    func place(wristbandID: UUID, at order: Double) async throws {
        let (client, userID) = try session()
        try await client.from("wristbands").update(["tie_order": order])
            .eq("id", value: wristbandID.uuidString)
            .eq("user_id", value: userID.uuidString)
            .execute()
    }

    private func session() throws -> (SupabaseClient, UUID) {
        guard let client, let userID = client.auth.currentUser?.id else { throw ProfileReaderError.notConfigured }
        return (client, userID)
    }
}
