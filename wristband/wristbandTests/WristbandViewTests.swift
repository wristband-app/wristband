//
//  WristbandViewTests.swift
//  wristbandTests
//
//  Swift Testing suite for F0-04 wristband-view-datetile acceptance criteria.
//  Spec: .pipeline/f0-wristband-view-datetile/spec.md
//
//  AC-9:  WristbandAccessibilityLabel.label(for:variant:) is a pure function
//         matching all three variant templates exactly.
//  AC-10: WristbandView.stubMonth(from:) and stubDay(from:) are deterministic.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Accessibility label tests

@MainActor
@Suite("Wristband accessibility label")
struct WristbandAccessibilityLabelTests {

    // November 7 2026, pinned via DateComponents for time-zone-independent construction.
    private static let nov7_2026: Date = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: DateComponents(year: 2026, month: 11, day: 7))!
    }()

    private static let nightFever = Wristband(
        eventName: "Night Fever",
        venueName: "Rogers Place",
        date: nov7_2026,
        score: 9,
        serial: nil
    )

    private static let nightFeverScore10 = Wristband(
        eventName: "Night Fever",
        venueName: "Rogers Place",
        date: nov7_2026,
        score: 10,
        serial: nil
    )

    private static let nightFeverNoScore = Wristband(
        eventName: "Night Fever",
        venueName: "Rogers Place",
        date: nov7_2026,
        score: nil,
        serial: nil
    )

    // UTC calendar shared by all label tests so the date formats deterministically
    // regardless of the host simulator's timezone.
    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    @Test("yours variant with score renders full template")
    func yoursVariantWithScore() {
        let label = WristbandAccessibilityLabel.label(
            for: Self.nightFever,
            variant: .yours,
            calendar: Self.utcCalendar
        )
        #expect(
            label == "Your wristband. Night Fever, Rogers Place, November 7 2026. Rated 9 out of 10.",
            "Expected full yours template, got: \(label)"
        )
    }

    @Test("friend variant prepends owner name")
    func friendVariantPrependsOwnerName() {
        let label = WristbandAccessibilityLabel.label(
            for: Self.nightFeverScore10,
            variant: .friend(ownerFirstName: "Sam"),
            calendar: Self.utcCalendar
        )
        #expect(
            label == "Sam's wristband. Night Fever, Rogers Place, November 7 2026. Rated 10 out of 10.",
            "Expected friend template with Sam, got: \(label)"
        )
    }

    @Test("notLogged variant drops score clause")
    func notLoggedVariantDropsScoreClause() {
        let label = WristbandAccessibilityLabel.label(
            for: Self.nightFeverNoScore,
            variant: .notLogged,
            calendar: Self.utcCalendar
        )
        #expect(
            label == "Not logged yet. Night Fever, Rogers Place, November 7 2026.",
            "Expected notLogged template, got: \(label)"
        )
    }

    @Test("yours with nil score drops Rated clause")
    func yoursWithNilScoreDropsRatedClause() {
        let label = WristbandAccessibilityLabel.label(
            for: Self.nightFeverNoScore,
            variant: .yours,
            calendar: Self.utcCalendar
        )
        #expect(
            label == "Your wristband. Night Fever, Rogers Place, November 7 2026.",
            "Expected label without Rated clause, got: \(label)"
        )
    }
}

// MARK: - Stub formatting tests

@MainActor
@Suite("Wristband stub formatting")
struct WristbandStubFormattingTests {

    // MARK: - stubMonth

    @Test("stubMonth returns correct 3-letter uppercase abbreviation",
          arguments: [
              (year: 2026, month: 1,  expected: "JAN"),
              (year: 2026, month: 7,  expected: "JUL"),
              (year: 2026, month: 11, expected: "NOV"),
              (year: 2026, month: 12, expected: "DEC"),
          ])
    func stubMonthAbbreviation(year: Int, month: Int, expected: String) throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let date = try #require(
            cal.date(from: DateComponents(year: year, month: month, day: 1)),
            "Could not construct date for \(year)-\(month)"
        )
        // Pass the UTC calendar so the formatter uses UTC, matching date construction above.
        let result = WristbandView.stubMonth(from: date, calendar: cal)
        #expect(result == expected, "stubMonth returned \(result), expected \(expected)")
    }

    // MARK: - stubDay

    @Test("stubDay returns zero-padded two-digit day",
          arguments: [
              (day: 1,  expected: "01"),
              (day: 7,  expected: "07"),
              (day: 22, expected: "22"),
              (day: 31, expected: "31"),
          ])
    func stubDayZeroPadded(day: Int, expected: String) throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let date = try #require(
            cal.date(from: DateComponents(year: 2026, month: 1, day: day)),
            "Could not construct date for day \(day)"
        )
        let result = WristbandView.stubDay(from: date, calendar: cal)
        #expect(result == expected, "stubDay returned \(result), expected \(expected)")
    }
}

// MARK: - Subtitle suffix (F5-01)

@MainActor
@Suite("Wristband subtitle")
struct WristbandSubtitleTests {

    private static var utc: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }
    private static let nov7_2026 = utc.date(from: DateComponents(year: 2026, month: 11, day: 7))!

    @Test("subtitle without a suffix is 'Venue · Year'")
    func withoutSuffix() {
        #expect(WristbandView.subtitle(venue: "Rogers Place", date: Self.nov7_2026, suffix: nil, calendar: Self.utc)
                == "Rogers Place · 2026")
    }

    @Test("subtitle with a suffix adds two spaces each side of the dot")
    func withSuffix() {
        #expect(WristbandView.subtitle(venue: "Rogers Place", date: Self.nov7_2026, suffix: "+6 more", calendar: Self.utc)
                == "Rogers Place · 2026  ·  +6 more")
    }
}
