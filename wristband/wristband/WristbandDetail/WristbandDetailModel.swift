//
//  WristbandDetailModel.swift
//  wristband
//
//  Pure value logic for the Wristband detail screen (F5-02): rank among your own wristbands,
//  stat-cell text and the "With" line. Foundation only.
//

import Foundation

struct WristbandRank: Equatable, Sendable {
    let position: Int
    let total: Int

    var valueText: String { "#\(position)" }
    var captionText: String { "of \(total) all time" }
    var spoken: String { "Ranked \(position) of \(total) all time" }
}

enum WristbandRanking {
    /// Score desc, then show date desc, then serial desc. Lineup lists in this exact order.
    static func ranked(_ items: [ProfileWristband]) -> [ProfileWristband] {
        items.sorted {
            if $0.score != $1.score { return ($0.score ?? -1) > ($1.score ?? -1) }
            if $0.event.startsAt != $1.event.startsAt { return $0.event.startsAt > $1.event.startsAt }
            return $0.serial > $1.serial
        }
    }

    /// Nil when `id` isn't in `items`.
    static func rank(of id: UUID, in items: [ProfileWristband]) -> WristbandRank? {
        let sorted = ranked(items)
        guard let index = sorted.firstIndex(where: { $0.id == id }) else { return nil }
        return WristbandRank(position: index + 1, total: sorted.count)
    }
}

enum DetailStatText {

    typealias Cell = (value: String, caption: String, spoken: String)

    static func average(_ state: SectionState<EventScore>) -> Cell {
        switch state {
        case .loading:
            return ("—", "everyone's average", "Loading everyone's average")
        case .loaded(let score) where score.isShown:
            return (score.averageDisplay, "everyone's average",
                    "Everyone's average \(score.averageDisplay) out of 10, \(score.count) ratings")
        case .loaded(let score):
            return ("—", score.countCaption,
                    "Everyone's average: no score yet. \(score.count) of \(EventScore.minimumRatings) ratings needed")
        case .unavailable:
            return ("—", "everyone's average", "Everyone's average not available")
        }
    }

    static func friends(_ state: SectionState<[FriendWristbandEntry]>) -> Cell {
        switch state {
        case .loading:
            return ("—", "friends there", "Loading friends")
        case .loaded(let entries):
            let count = entries.count
            let caption = count == 1 ? "friend there" : "friends there"
            return ("\(count)", caption, "\(count) \(caption)")
        case .unavailable:
            return ("—", "friends there", "Friends not available")
        }
    }
}

enum WithNames {

    /// First word of each name: "Maya", "Maya and Dev", "Maya, Dev and Sam", "Maya, Dev and 2 others".
    static func text(_ displayNames: [String]) -> String? {
        let firsts = displayNames.map { $0.split(separator: " ").first.map(String.init) ?? $0 }
        switch firsts.count {
        case 0: return nil
        case 1: return firsts[0]
        case 2: return "\(firsts[0]) and \(firsts[1])"
        case 3: return "\(firsts[0]), \(firsts[1]) and \(firsts[2])"
        default: return "\(firsts[0]), \(firsts[1]) and \(firsts.count - 2) others"
        }
    }

    /// Up to two initials from the first two words, uppercased; "?" when empty.
    static func initials(_ displayName: String) -> String {
        let letters = displayName.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}
