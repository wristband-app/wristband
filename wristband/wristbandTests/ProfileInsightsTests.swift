//
//  ProfileInsightsTests.swift
//  wristbandTests
//
//  F5-01: stats, grouping, taste cards, rounding, normalisation and fan stagger.
//  Fixture is the 11 wristbands from V4Profile.dc.html.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("Profile insights")
struct ProfileInsightsTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()
    private static let posix = Locale(identifier: "en_US_POSIX")

    private func item(_ name: String, _ venue: String, _ date: String, _ score: Int?,
                      city: String? = "Edmonton", serial: Int = 1) -> ProfileWristband {
        let startsAt = ISO8601DateFormatter().date(from: date)!
        let event = Event(id: UUID(), name: name, venueName: venue, venueCity: city, startsAt: startsAt,
                          year: 2026, source: "test", sourceId: UUID().uuidString)
        return ProfileWristband(id: UUID(), score: score, serial: serial, event: event)
    }

    private var fixture: [ProfileWristband] { ProfileFixtures.wristbands() }

    // MARK: Stats

    @Test("stats match the HTML fixture: 11 / 10 / 8.1 / 8")
    func fixtureStats() {
        #expect(ProfileInsights.stats(fixture) == ProfileStats(shows: 11, artists: 10, averageText: "8.1", venues: 8))
    }

    @Test("empty stats are zero with a dash average")
    func emptyStats() {
        #expect(ProfileInsights.stats([]) == ProfileStats(shows: 0, artists: 0, averageText: "–", venues: 0))
    }

    @Test("artist names are normalised for case, whitespace and diacritics")
    func artistNormalisation() {
        let items = [
            item("Night Fever", "A", "2026-01-01T12:00:00Z", 5),
            item(" night fever ", "A", "2026-01-02T12:00:00Z", 5),
            item("Night Févér", "A", "2026-01-03T12:00:00Z", 5),
        ]
        #expect(ProfileInsights.stats(items).artists == 1)
    }

    @Test("same venue name in different cities counts as two venues")
    func venueIncludesCity() {
        let items = [
            item("A", "Union Hall", "2026-01-01T12:00:00Z", 5, city: "Edmonton"),
            item("B", "Union Hall", "2026-01-02T12:00:00Z", 5, city: "Calgary"),
        ]
        #expect(ProfileInsights.stats(items).venues == 2)
        #expect(ProfileInsights.groups(items, by: .venue, calendar: Self.utc).count == 2)
    }

    // MARK: Average

    @Test("averageTenths rounds half up", arguments: [
        ([8, 9], 85), ([7, 8, 8], 77), ([8, 8, 8, 9], 83), ([9], 90),
    ])
    func averageRounding(scores: [Int], expected: Int) {
        #expect(ProfileInsights.averageTenths(scores.map { Optional($0) }) == expected)
    }

    @Test("averageTenths ignores unrated logs")
    func averageSkipsUnrated() {
        #expect(ProfileInsights.averageTenths([8, nil, 10]) == 90)
        #expect(ProfileInsights.averageTenths([nil, nil]) == nil)
    }

    @Test("averageTenths of nothing is nil, and tenths format with a point")
    func averageEdges() {
        #expect(ProfileInsights.averageTenths([]) == nil)
        #expect(ProfileInsights.formatTenths(81) == "8.1")
        #expect(ProfileInsights.formatTenths(100) == "10.0")
    }

    // MARK: Grouping

    @Test("year groups run newest year first with newest items first")
    func yearGroups() {
        let groups = ProfileInsights.groups(fixture, by: .year, calendar: Self.utc)
        #expect(groups.map(\.title) == ["2026", "2025", "2024"])
        #expect(groups.map(\.subtitle) == ["7 shows · 8.0 avg", "3 shows · 8.3 avg", "1 show · 8.0 avg"])
        #expect(groups[0].items.first?.event.name == "Night Fever")
        #expect(groups[0].items.map(\.event.startsAt) == groups[0].items.map(\.event.startsAt).sorted(by: >))
    }

    @Test("year grouping uses the injected calendar")
    func yearUsesCalendar() {
        var edmonton = Calendar(identifier: .gregorian)
        edmonton.timeZone = TimeZone(identifier: "America/Edmonton")!
        // 2027-01-01 03:00 UTC is still Dec 31 2026 in Edmonton.
        let items = [item("A", "V", "2027-01-01T03:00:00Z", 5)]
        #expect(ProfileInsights.groups(items, by: .year, calendar: edmonton).first?.title == "2026")
        #expect(ProfileInsights.groups(items, by: .year, calendar: Self.utc).first?.title == "2027")
    }

    @Test("venue groups sort by count, then most recent, then title")
    func venueGroups() {
        let groups = ProfileInsights.groups(fixture, by: .venue, calendar: Self.utc)
        #expect(groups.prefix(3).map(\.title) == ["Rogers Place", "The Starlite Room", "Midway"])
        #expect(groups.prefix(3).allSatisfy { $0.items.count == 2 })
        #expect(groups.dropFirst(3).allSatisfy { $0.items.count == 1 })
    }

    @Test("score groups use fixed buckets and hide empty ones")
    func scoreGroups() {
        let items = [
            item("A", "V", "2026-01-01T12:00:00Z", 9), item("B", "V", "2026-01-02T12:00:00Z", 10),
            item("C", "V", "2026-01-03T12:00:00Z", 8), item("D", "V", "2026-01-04T12:00:00Z", 7),
            item("E", "V", "2026-01-05T12:00:00Z", 6), item("F", "V", "2026-01-06T12:00:00Z", 0),
        ]
        let groups = ProfileInsights.groups(items, by: .score, calendar: Self.utc)
        #expect(groups.map(\.title) == ["All-timers", "Solid nights", "Off nights"])
        #expect(groups.map(\.items.count) == [2, 2, 2])

        let onlyHigh = ProfileInsights.groups([items[0]], by: .score, calendar: Self.utc)
        #expect(onlyHigh.map(\.title) == ["All-timers"])

        let unrated = ProfileInsights.groups(
            [item("G", "V", "2026-01-07T12:00:00Z", nil)],
            by: .score,
            calendar: Self.utc
        )
        #expect(unrated.map(\.title) == ["Unrated"])
    }

    // MARK: Taste cards

    @Test("fixture taste cards")
    func fixtureTaste() {
        let cards = ProfileInsights.tasteCards(fixture, calendar: Self.utc, locale: Self.posix)
        #expect(cards.map(\.kind) == [.mostSeen, .homeVenue, .busiestMonth])
        #expect(cards.map(\.value) == ["Night Fever", "Rogers Place", "August"])
        #expect(cards.map(\.detail) == ["2 shows", "2 shows · 8.5 avg", "2 shows"])
    }

    @Test("no taste cards when everything is distinct")
    func noTasteWhenDistinct() {
        let items = [
            item("A", "V1", "2026-01-01T12:00:00Z", 5),
            item("B", "V2", "2026-02-01T12:00:00Z", 5),
        ]
        #expect(ProfileInsights.tasteCards(items, calendar: Self.utc, locale: Self.posix).isEmpty)
    }

    @Test("home venue ties go to the higher average")
    func homeVenueTieBreak() {
        let items = [
            item("A", "Low", "2026-03-01T12:00:00Z", 5), item("B", "Low", "2026-04-01T12:00:00Z", 5),
            item("C", "High", "2025-03-01T12:00:00Z", 9), item("D", "High", "2025-04-01T12:00:00Z", 9),
        ]
        let card = ProfileInsights.tasteCards(items, calendar: Self.utc, locale: Self.posix)
            .first { $0.kind == .homeVenue }
        #expect(card?.value == "High")
    }

    // MARK: Fan stagger

    @Test("expanding delays rise 40ms a row and cap at 320ms")
    func expandingDelays() {
        #expect(FanStagger.delay(index: 1, count: 12, expanding: true) == 0)
        #expect(FanStagger.delay(index: 2, count: 12, expanding: true) == 0.04)
        #expect(FanStagger.delay(index: 10, count: 12, expanding: true) == 0.32)
        #expect(FanStagger.delay(index: 11, count: 12, expanding: true) == 0.32)
    }

    @Test("collapsing runs in reverse order")
    func collapsingDelays() {
        #expect(FanStagger.delay(index: 3, count: 4, expanding: false) == 0)
        #expect(FanStagger.delay(index: 1, count: 4, expanding: false) == 0.08)
    }
}
