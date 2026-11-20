//
//  ProfileGapTests.swift
//  wristbandTests
//
//  F5-01 QA: header fallbacks, taste thresholds and ties, grouping edge cases, VM states.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("Profile QA gaps")
struct ProfileGapTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()
    private static let posix = Locale(identifier: "en_US_POSIX")
    private let id = UUID()

    private func item(_ name: String, _ venue: String, _ date: String, _ score: Int,
                      city: String? = "Edmonton") -> ProfileWristband {
        let startsAt = ISO8601DateFormatter().date(from: date)!
        let event = Event(id: UUID(), name: name, venueName: venue, venueCity: city, startsAt: startsAt,
                          year: 2026, source: "test", sourceId: UUID().uuidString)
        return ProfileWristband(id: UUID(), score: score, serial: 1, event: event)
    }

    // MARK: Header

    @Test("name falls back display_name, username, then You; blanks are ignored")
    func nameFallback() {
        #expect(ProfileHeader(userID: id, username: "jo", displayName: " Jordan ", city: nil).name == "Jordan")
        #expect(ProfileHeader(userID: id, username: "jo", displayName: "  ", city: nil).name == "jo")
        #expect(ProfileHeader(userID: id, username: "jo", displayName: nil, city: nil).name == "jo")
        #expect(ProfileHeader(userID: id, username: nil, displayName: nil, city: "X").name == "You")
        #expect(ProfileHeader(userID: id, username: " ", displayName: "", city: nil).name == "You")
    }

    @Test("handle line includes city only when present")
    func handleLine() {
        #expect(ProfileHeader(userID: id, username: "jo", displayName: nil, city: "Edmonton").handleLine == "@jo · Edmonton")
        #expect(ProfileHeader(userID: id, username: "jo", displayName: nil, city: nil).handleLine == "@jo")
        #expect(ProfileHeader(userID: id, username: "jo", displayName: nil, city: "  ").handleLine == "@jo")
        #expect(ProfileHeader(userID: id, username: nil, displayName: "A", city: "Edmonton").handleLine == nil)
    }

    @Test("initial is the uppercased first character of the name")
    func initial() {
        #expect(ProfileHeader(userID: id, username: nil, displayName: "jordan", city: nil).initial == "J")
        #expect(ProfileHeader(userID: id, username: nil, displayName: nil, city: nil).initial == "Y")
    }

    // MARK: Taste thresholds

    @Test("a single repeated event, venue or month alone each qualify independently")
    func tasteThresholds() {
        // Same event twice at different venues in different months: only Most seen.
        let a = [item("Night", "V1", "2026-01-05T12:00:00Z", 5), item("Night", "V2", "2026-02-05T12:00:00Z", 5)]
        #expect(ProfileInsights.tasteCards(a, calendar: Self.utc, locale: Self.posix).map(\.kind) == [.mostSeen])
        // Same venue twice, different events and months: only Home venue.
        let b = [item("A", "V", "2026-01-05T12:00:00Z", 5), item("B", "V", "2026-02-05T12:00:00Z", 7)]
        let cardsB = ProfileInsights.tasteCards(b, calendar: Self.utc, locale: Self.posix)
        #expect(cardsB.map(\.kind) == [.homeVenue])
        #expect(cardsB.first?.detail == "2 shows · 6.0 avg")
        // Same month, different years/venues/events: only Busiest month.
        let c = [item("A", "V1", "2025-03-05T12:00:00Z", 5), item("B", "V2", "2026-03-05T12:00:00Z", 7)]
        let cardsC = ProfileInsights.tasteCards(c, calendar: Self.utc, locale: Self.posix)
        #expect(cardsC.map(\.kind) == [.busiestMonth])
        #expect(cardsC.first?.value == "March")
    }

    @Test("empty list gives no taste cards")
    func tasteEmpty() {
        #expect(ProfileInsights.tasteCards([], calendar: Self.utc, locale: Self.posix).isEmpty)
    }

    @Test("most seen tie goes to the most recent show")
    func mostSeenTie() {
        let items = [
            item("Old", "V1", "2024-01-05T12:00:00Z", 5), item("Old", "V2", "2024-02-05T12:00:00Z", 5),
            item("New", "V3", "2026-03-05T12:00:00Z", 5), item("New", "V4", "2026-04-05T12:00:00Z", 5),
        ]
        let card = ProfileInsights.tasteCards(items, calendar: Self.utc, locale: Self.posix).first { $0.kind == .mostSeen }
        #expect(card?.value == "New")
    }

    // MARK: Grouping edges

    @Test("single-show group subtitle is singular")
    func singularSubtitle() {
        let groups = ProfileInsights.groups([item("A", "V", "2026-01-01T12:00:00Z", 9)], by: .year, calendar: Self.utc)
        #expect(groups.first?.subtitle == "1 show · 9.0 avg")
    }

    @Test("grouping an empty list yields no groups in every mode")
    func emptyGroups() {
        for mode in WristbandGrouping.allCases {
            #expect(ProfileInsights.groups([], by: mode, calendar: Self.utc).isEmpty)
        }
    }

    @Test("venue tie on count goes to the more recent show, then title")
    func venueTieRecency() {
        let items = [
            item("A", "Zed", "2026-05-01T12:00:00Z", 5), item("B", "Zed", "2026-05-02T12:00:00Z", 5),
            item("C", "Alpha", "2025-01-01T12:00:00Z", 5), item("D", "Alpha", "2025-01-02T12:00:00Z", 5),
        ]
        #expect(ProfileInsights.groups(items, by: .venue, calendar: Self.utc).map(\.title) == ["Zed", "Alpha"])
    }

    @Test("score boundaries 6/7 and 8/9 fall in the right bucket")
    func scoreBoundaries() {
        let items = [item("A", "V", "2026-01-01T12:00:00Z", 6), item("B", "V", "2026-01-02T12:00:00Z", 7),
                     item("C", "V", "2026-01-03T12:00:00Z", 8), item("D", "V", "2026-01-04T12:00:00Z", 9)]
        let g = ProfileInsights.groups(items, by: .score, calendar: Self.utc)
        #expect(g.map(\.title) == ["All-timers", "Solid nights", "Off nights"])
        #expect(g.map { $0.items.map(\.score) } == [[9], [8, 7], [6]])
    }

    // MARK: View model states

    @Test("empty account loads as empty with zeroed stats and no groups")
    func emptyAccount() async {
        let reader = StubProfileReader()
        let model = ProfileViewModel(reader: reader, calendar: Self.utc)
        await model.load()
        #expect(model.isEmpty)
        #expect(model.stats == ProfileStats(shows: 0, artists: 0, averageText: "–", venues: 0))
        #expect(model.groups.isEmpty)
        #expect(model.tasteCards.isEmpty)
        #expect(model.header != nil)
    }

    @Test("refresh failure toast carries the spec copy and the error variant")
    func toastCopy() async {
        let reader = StubProfileReader()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        let model = ProfileViewModel(reader: reader, calendar: Self.utc)
        await model.load()
        reader.wristbands = .failure(StubProfileReader.StubError())
        await model.refresh()
        #expect(model.refreshToast?.message == "We couldn't refresh your profile.")
        #expect(model.state == .loaded)
        #expect(model.stats.shows == 11)
    }

    @Test("follow-count failure on refresh also hides the counts line")
    func countsFailureOnRefresh() async {
        let reader = StubProfileReader()
        let model = ProfileViewModel(reader: reader, calendar: Self.utc)
        await model.load()
        #expect(model.followCounts != nil)
        reader.counts = .failure(StubProfileReader.StubError())
        await model.refresh()
        #expect(model.followCounts == nil)
        #expect(model.state == .loaded)
    }
}
