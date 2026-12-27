//
//  ExploreDetailTests.swift
//  wristbandTests
//
//  Detail text rules, the Maps item and the calendar draft (issue #156).
//

import Testing
import EventKit
import MapKit
import Foundation
@testable import wristband

@MainActor
@Suite("ExploreDetail")
struct ExploreDetailTests {

    private let locale = Locale(identifier: "en_US")
    private let zone = TimeZone(secondsFromGMT: -7 * 3600) ?? .gmt
    /// Friday, November 27, 2026, 8 PM in UTC-7.
    private let friday8PM = Date(timeIntervalSince1970: 1_795_834_800)

    private func event(
        cents: Int? = 7900, ticket: URL? = nil, doors: Date? = nil, distance: Double? = nil,
        city: String? = "Edmonton", end: Date? = nil
    ) -> ExploreEvent {
        ExploreEvent(
            id: UUID(), name: "Night Fever", category: .concert, venueName: "Rogers Place", venueCity: city,
            latitude: 53.5469, longitude: -113.4979, startsAt: friday8PM, doorsAt: doors, endsAt: end,
            priceMinCents: cents, priceCurrency: cents == nil ? nil : "CAD", ticketURL: ticket,
            distanceMeters: distance
        )
    }

    private let link = URL(string: "https://www.ticketmaster.ca/")

    @Test func ticketsRowTitleFallsBackToTickets() {
        #expect(event(cents: 7900).ticketsRowTitle == "From $79")
        #expect(event(cents: nil, ticket: link).ticketsRowTitle == "Tickets")
    }

    @Test func venueDetailTextPrefersDistanceThenCity() {
        #expect(event(distance: 1200).venueDetailText(locale: Locale(identifier: "en_CA")) == "1.2 km away")
        #expect(event().venueDetailText(locale: locale) == "Edmonton")
        #expect(event(city: nil).venueDetailText(locale: locale) == nil)
    }

    @Test func whenTextPrefersDoorsAndDropsTheTimeOnceOver() {
        let before = friday8PM.addingTimeInterval(-86_400)
        #expect(event().detailWhenText(locale: locale, timeZone: zone, now: before) == "Fri, Nov 27 · 8 PM")
        let doors = event(doors: friday8PM.addingTimeInterval(-3_600))
        #expect(doors.detailWhenText(locale: locale, timeZone: zone, now: before) == "Fri, Nov 27 · doors 7 PM")
        #expect(event().detailWhenText(locale: locale, timeZone: zone, now: friday8PM.addingTimeInterval(86_400)).hasSuffix("2026"))
    }

    @Test func sleepsCountNightsNotHours() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        #expect(event().sleeps(now: friday8PM.addingTimeInterval(-3_600), calendar: calendar) == 0)
        // 11 PM the night before is 21 hours away, but it is one sleep.
        #expect(event().sleeps(now: friday8PM.addingTimeInterval(-21 * 3_600), calendar: calendar) == 1)
        #expect(event().sleeps(now: friday8PM.addingTimeInterval(-20 * 86_400), calendar: calendar) == 20)
        #expect(event().sleeps(now: friday8PM.addingTimeInterval(86_400), calendar: calendar) == nil)
    }

    @Test func detailSubtitleIsCategoryAndVenue() {
        #expect(event().detailSubtitle == "Concert · Rogers Place")
    }

    @Test func calendarEndDateDefaultsToThreeHours() {
        #expect(event().calendarEndDate == friday8PM.addingTimeInterval(3 * 3600))
        let end = friday8PM.addingTimeInterval(7200)
        #expect(event(end: end).calendarEndDate == end)
    }

    @Test func calendarDraftCarriesTheEventFields() {
        let draft = ExploreCalendarDraft.makeEvent(for: event(ticket: link), in: EKEventStore())
        #expect(draft.title == "Night Fever")
        #expect(draft.startDate == friday8PM)
        #expect(draft.endDate == friday8PM.addingTimeInterval(3 * 3600))
        #expect(draft.location == "Rogers Place, Edmonton")
        #expect(draft.url == link)
    }

    @Test func calendarLocationIsTheVenueAloneWithoutACity() {
        #expect(event(city: nil).calendarLocation == "Rogers Place")
    }

    @Test func mapItemHasVenueNameAndCoordinate() {
        let item = event().mapItem
        #expect(item.name == "Rogers Place")
        #expect(item.location.coordinate.latitude == 53.5469)
        #expect(item.location.coordinate.longitude == -113.4979)
    }
}
