//
//  YearRecap.swift
//  wristband
//
//  The numbers behind "Your 2026 so far". Pure: built from the wristbands already on screen.
//

import Foundation

struct YearRecap: Identifiable, Equatable {

    struct Fact: Identifiable, Equatable {
        let label: String
        let value: String
        var id: String { label }
    }

    let year: Int
    let isCurrentYear: Bool
    let count: Int
    /// January to December: the best night of each month, nil for a month without a show.
    let months: [BandStyle?]
    let facts: [Fact]

    var id: Int { year }

    /// This year, or the latest year with a show when this one has none yet.
    init?(_ items: [ProfileWristband], now: Date, calendar: Calendar, locale: Locale = .current) {
        let current = calendar.component(.year, from: now)
        let byYear = Dictionary(grouping: items) { calendar.component(.year, from: $0.event.startsAt) }
        guard let year = byYear.keys.filter({ $0 <= current }).max(), let shows = byYear[year] else { return nil }

        /// Highest score, then the most recent.
        func best(_ shows: [ProfileWristband]) -> ProfileWristband? {
            shows.max { ($0.score ?? 0, $0.event.startsAt) < ($1.score ?? 0, $1.event.startsAt) }
        }
        let byMonth = Dictionary(grouping: shows) { calendar.component(.month, from: $0.event.startsAt) }

        self.year = year
        isCurrentYear = year == current
        count = shows.count
        months = (1...12).map { byMonth[$0].flatMap(best)?.wristband.style }

        let average = ProfileInsights.averageTenths(shows.map(\.score)).map(ProfileInsights.formatTenths)
        let taste = ProfileInsights.tasteCards(shows, calendar: calendar, locale: locale)
        func value(_ kind: TasteCard.Kind) -> String? { taste.first { $0.kind == kind }?.value }
        let rows: [(String, String?)] = [
            ("Best night", best(shows).flatMap { $0.score == nil ? nil : $0.event.name }),
            ("Home venue", value(.homeVenue)),
            ("Busiest month", value(.busiestMonth)),
            ("Average", average),
        ]
        facts = Array(rows.compactMap { label, value in value.map { Fact(label: label, value: $0) } }.prefix(3))
    }

    /// "Eight nights out."
    var title: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = Locale(identifier: "en")
        let spelled = count <= 20 ? formatter.string(from: count as NSNumber) : nil
        let number = spelled.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "\(count)"
        return "\(number) \(count == 1 ? "night" : "nights") out."
    }
}
