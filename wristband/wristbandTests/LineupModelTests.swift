//
//  LineupModelTests.swift
//  wristbandTests
//
//  F6-01: Lineup scope filter, ranking, summary and spoken label (T1-T11).
//

import Testing
import Foundation
@testable import wristband

@Suite("Lineup model")
struct LineupModelTests {

    private static func calendar(offsetHours: Int = 0) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: offsetHours * 3600)!
        return cal
    }
    private static let utc = calendar()
    private static func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    private static func item(_ name: String, score: Int, startsAt: Date, serial: Int) -> ProfileWristband {
        let event = Event(
            id: UUID(), name: name, venueName: "Venue", venueCity: "Edmonton", startsAt: startsAt,
            year: 2026, source: "test", sourceId: name
        )
        return ProfileWristband(id: UUID(), score: score, serial: serial, event: event)
    }

    private let now2026 = LineupModelTests.date("2026-06-01T12:00:00Z")

    private func all() -> [LineupRow] {
        Lineup.rows(ProfileFixtures.wristbands(), scope: .allTime, now: now2026, calendar: Self.utc)
    }

    @Test func combineSearchTermsAcrossFields() {
        func ranks(_ query: String) -> [Int] {
            Lineup.visibleRows(all(), query: query, sort: .recent, calendar: Self.utc).map(\.rank)
        }
        #expect(ranks("  2024  night FEVER ") == [8])
        #expect(ranks("Rogers Edmonton") == [2, 5])
        #expect(ranks("Edmonton 2024 Rogers").isEmpty)
        #expect(ranks("2") == [3])
    }

    @Test func searchUsesDisplayedYearAndTour() {
        let event = Event(id: UUID(), name: "Show", venueName: "Hall", venueCity: nil,
                          startsAt: Self.date("2026-01-01T01:00:00Z"), year: 2026,
                          source: "test", sourceId: "1", artistName: "Björk", tourName: "Cornucopia")
        let item = ProfileWristband(id: UUID(), score: 9, serial: 1, event: event)
        let rows = [LineupRow(rank: 4, item: item)]
        let local = Self.calendar(offsetHours: -7)
        #expect(Lineup.visibleRows(rows, query: "bjork 2025 cornucopia", sort: .ranked, calendar: local) == rows)
        #expect(Lineup.visibleRows(rows, query: "2026", sort: .ranked, calendar: local).isEmpty)
    }

    @Test("T1 all time order matches the spec and ranks are 1...11")
    func t1AllTimeOrder() {
        let rows = all()
        let expected = ["Harbor Lights", "Night Fever", "Folk Fest · Day 2", "Big Quiet", "Glass Coast",
                        "Cassette Hearts", "Moth & Wire", "Night Fever", "Low Satellites",
                        "Battle of the Bands", "Afterglow"]
        #expect(rows.map(\.item.event.name) == expected)
        #expect(rows.map(\.rank) == Array(1...11))
        // The two Night Fevers: 2026-11-07 is rank 2, 2024 is rank 8.
        #expect(Self.utc.component(.year, from: rows[1].item.event.startsAt) == 2026)
        #expect(Self.utc.component(.year, from: rows[7].item.event.startsAt) == 2024)
    }

    @Test("T2 same score, newer show first")
    func t2DateTiebreak() {
        let older = Self.item("Old", score: 8, startsAt: Self.date("2025-01-01T19:00:00Z"), serial: 99)
        let newer = Self.item("New", score: 8, startsAt: Self.date("2026-01-01T19:00:00Z"), serial: 1)
        let rows = Lineup.rows([older, newer], scope: .allTime, now: now2026, calendar: Self.utc)
        #expect(rows.map(\.item.event.name) == ["New", "Old"])
    }

    @Test("T3 same score and date, higher serial first")
    func t3SerialTiebreak() {
        let d = Self.date("2026-01-01T19:00:00Z")
        let low = Self.item("Low", score: 8, startsAt: d, serial: 1)
        let high = Self.item("High", score: 8, startsAt: d, serial: 5)
        let rows = Lineup.rows([low, high], scope: .allTime, now: now2026, calendar: Self.utc)
        #expect(rows.map(\.item.event.name) == ["High", "Low"])
    }

    @Test("T4 detail rank equals all time Lineup rank for every fixture")
    func t4SharedComparator() {
        let items = ProfileFixtures.wristbands()
        for row in all() {
            #expect(WristbandRanking.rank(of: row.item.id, in: items)?.position == row.rank)
        }
    }

    @Test("T5 this year filters by the year of now and re-ranks")
    func t5ThisYear() {
        let items = ProfileFixtures.wristbands()
        let r2026 = Lineup.rows(items, scope: .thisYear, now: now2026, calendar: Self.utc)
        #expect(r2026.count == 7)
        #expect(r2026.map(\.rank) == Array(1...7))
        #expect(r2026.allSatisfy { Self.utc.component(.year, from: $0.item.event.startsAt) == 2026 })
        #expect(r2026.first?.item.event.name == "Harbor Lights")

        let r2025 = Lineup.rows(items, scope: .thisYear, now: Self.date("2025-06-01T00:00:00Z"), calendar: Self.utc)
        #expect(r2025.count == 3)
        #expect(Lineup.rows(items, scope: .thisYear, now: Self.date("2030-06-01T00:00:00Z"), calendar: Self.utc).isEmpty)
    }

    @Test("T6 the injected calendar decides the year boundary")
    func t6Boundary() {
        // 2027-01-01T06:30Z is 2026-12-31 23:30 in UTC-7 and 2027-01-01 07:30 in UTC+1.
        let edge = Self.item("Edge", score: 8, startsAt: Self.date("2027-01-01T06:30:00Z"), serial: 1)
        let behind = Lineup.rows([edge], scope: .thisYear, now: now2026, calendar: Self.calendar(offsetHours: -7))
        let ahead = Lineup.rows([edge], scope: .thisYear, now: now2026, calendar: Self.calendar(offsetHours: 1))
        #expect(behind.count == 1)
        #expect(ahead.isEmpty)
    }

    @Test("T7 untagged shows stay out of Festivals")
    func t7Festivals() {
        #expect(Lineup.rows(ProfileFixtures.wristbands(), scope: .festivals, now: now2026, calendar: Self.utc).isEmpty)
    }

    @Test("Festivals uses only tagged shows and retains the tag across edits")
    func rankedFestivals() {
        var first = Self.item("Day one", score: 7, startsAt: now2026, serial: 1)
        first.category = .festival
        var second = Self.item("Day two", score: 8, startsAt: now2026, serial: 2)
        second.category = .festival
        var concert = Self.item("Festival Hall", score: 10, startsAt: now2026, serial: 3)
        concert.category = .concert
        let unknown = Self.item("Folk Fest", score: 9, startsAt: now2026, serial: 4)
        let items = [first, concert, unknown, second]
        let rows = Lineup.rows(items, scope: .festivals, now: now2026, calendar: Self.utc)
        #expect(rows.map(\.id) == [second.id, first.id])
        #expect(rows.map(\.rank) == [1, 2])
        let edited = first.edited(score: 10, note: "Encore", visibility: first.visibility)
        let updated = Lineup.rows([edited, second], scope: .festivals, now: now2026, calendar: Self.utc)
        #expect(updated.map(\.id) == [first.id, second.id])
        #expect(Lineup.rows(items, scope: .allTime, now: now2026, calendar: Self.utc).count == 4)
    }

    @Test("T8 summary text")
    func t8Summary() {
        let items = ProfileFixtures.wristbands()
        #expect(Lineup.summary(all()) == "11 shows ranked · 8.1 average")
        let year = Lineup.rows(items, scope: .thisYear, now: now2026, calendar: Self.utc)
        #expect(Lineup.summary(year) == "7 shows ranked · 8.0 average")
        let one = Lineup.rows([Self.item("Solo", score: 9, startsAt: now2026, serial: 1)],
                              scope: .allTime, now: now2026, calendar: Self.utc)
        #expect(Lineup.summary(one) == "1 show ranked · 9.0 average")
        #expect(Lineup.summary([]) == nil)
    }

    @Test("T9 isTopThree is true for ranks 1-3 only")
    func t9TopThree() {
        #expect(all().map(\.isTopThree) == [true, true, true] + Array(repeating: false, count: 8))
    }

    @Test("T10 spoken label for rank 1")
    func t10SpokenLabel() {
        let label = Lineup.spokenLabel(all()[0], calendar: Self.utc)
        #expect(label == "Rank 1. Your wristband. Harbor Lights, Commonwealth Stadium, July 22 2026. Rated 10 out of 10.")
    }

    @Test("T11 empty input is empty for every scope")
    func t11Empty() {
        for scope in LineupScope.allCases {
            #expect(Lineup.rows([], scope: scope, now: now2026, calendar: Self.utc).isEmpty)
        }
    }

    @Test("scope titles and row year")
    func titlesAndYear() {
        #expect(LineupScope.allCases.map(\.title) == ["All time", "This year", "Festivals"])
        #expect(Lineup.year(of: all()[0], calendar: Self.utc) == 2026)
    }
}
