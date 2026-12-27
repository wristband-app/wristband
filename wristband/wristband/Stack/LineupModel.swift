//
//  LineupModel.swift
//  wristband
//
//  Pure value logic for the Lineup screen (F6-01): scope filter, ranking and summary.
//  Foundation only.
//

import Foundation

enum LineupScope: String, CaseIterable, Identifiable {
    case allTime, thisYear, festivals

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allTime: "All time"
        case .thisYear: "This year"
        case .festivals: "Festivals"
        }
    }
}

struct LineupRow: Identifiable, Equatable {
    /// 1-based position within the current scope.
    let rank: Int
    let item: ProfileWristband

    var id: UUID { item.id }
    var isTopThree: Bool { rank <= 3 }
}

enum Lineup {

    /// Filters by scope, sorts with the same comparator as the detail rank, numbers 1...n.
    static func rows(_ items: [ProfileWristband], scope: LineupScope, now: Date, calendar: Calendar) -> [LineupRow] {
        let scoped: [ProfileWristband]
        switch scope {
        case .allTime:
            scoped = items
        case .thisYear:
            let year = calendar.component(.year, from: now)
            scoped = items.filter { calendar.component(.year, from: $0.event.startsAt) == year }
        case .festivals:
            scoped = items.filter { $0.category == .festival }
        }
        return WristbandRanking.ranked(scoped).enumerated().map { LineupRow(rank: $0.offset + 1, item: $0.element) }
    }

    /// Searching keeps the score rank within the chosen time range.
    static func visibleRows(
        _ ranked: [LineupRow], query: String, calendar: Calendar
    ) -> [LineupRow] {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return terms.isEmpty ? ranked : ranked.filter { row in
            let event = row.item.event
            let fields = [event.name, event.venueName, event.artistName, event.venueCity, event.tourName]
                .compactMap { $0 }
            return terms.allSatisfy { term in
                // A partial number such as "2" should still find Day 2 without matching every year.
                fields.contains { $0.localizedStandardContains(term) }
                    || (term.count == 4 && term == String(year(of: row, calendar: calendar)))
            }
        }
    }

    /// "11 shows ranked · 8.1 average"; nil when there are no rows.
    static func summary(_ rows: [LineupRow]) -> String? {
        guard let tenths = ProfileInsights.averageTenths(rows.map(\.item.score)) else { return nil }
        let count = rows.count == 1 ? "1 show" : "\(rows.count) shows"
        return "\(count) ranked · \(ProfileInsights.formatTenths(tenths)) average"
    }

    /// VoiceOver label: "Rank 1. Your wristband. Harbor Lights, ..."
    static func spokenLabel(_ row: LineupRow, calendar: Calendar) -> String {
        "Rank \(row.rank). " + WristbandAccessibilityLabel.label(for: row.item.wristband, variant: .yours, calendar: calendar)
    }

    /// Year shown in the row's meta line, on the same calendar as the scope filter.
    static func year(of row: LineupRow, calendar: Calendar) -> Int {
        calendar.component(.year, from: row.item.event.startsAt)
    }
}

extension [ProfileWristband] {
    /// The stack as drawn: oldest at the bottom.
    var towerBands: [WristbandTower.Band] {
        sorted { $0.event.startsAt < $1.event.startsAt }
            .map { WristbandTower.Band(id: $0.id, style: $0.wristband.style) }
    }
}
