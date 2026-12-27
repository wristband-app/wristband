//
//  YearRecapTests.swift
//  wristbandTests
//

import Foundation
import Testing
import UIKit
@testable import wristband

@MainActor
@Suite("Year recap")
struct YearRecapTests {

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func date(_ day: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: "\(day)T12:00:00Z"))
    }

    private func recap(_ items: [ProfileWristband], now: String) throws -> YearRecap? {
        YearRecap(items, now: try date(now), calendar: calendar, locale: Locale(identifier: "en_US"))
    }

    @Test func countsThisYearAndFillsOnlyTheMonthsWithAShow() throws {
        let recap = try #require(try recap(ProfileFixtures.wristbands(), now: "2026-12-01"))
        #expect(recap.year == 2026)
        #expect(recap.isCurrentYear)
        #expect(recap.title == "Seven nights out.")
        #expect(recap.months.map { $0 != nil }
            == [false, false, true, true, true, false, true, true, false, true, true, false])
        #expect(recap.facts.map(\.label) == ["Best night", "Home venue", "Average"])
        #expect(recap.facts.first?.value == "Harbor Lights")
        #expect(recap.facts.last?.value == "8.0")
    }

    @Test func aNewYearWithoutShowsKeepsTheLastOne() throws {
        let recap = try #require(try recap(ProfileFixtures.wristbands(), now: "2027-01-02"))
        #expect(recap.year == 2026)
        #expect(!recap.isCurrentYear)
    }

    @Test func nothingLoggedHasNoRecap() throws {
        #expect(try recap([], now: "2026-12-01") == nil)
    }

    @Test func bigYearsUseDigitsAndOneNightIsSingular() throws {
        let one = try #require(ProfileFixtures.wristbands().first)
        #expect(try recap([one], now: "2026-12-01")?.title == "One night out.")
        #expect(try recap(Array(repeating: one, count: 41), now: "2026-12-01")?.title == "41 nights out.")
    }

    @Test func theSharedImageIsStorySized() throws {
        let recap = try #require(try recap(ProfileFixtures.wristbands(), now: "2026-12-01"))
        let image = try #require(YearRecapPage.export(recap)?.uiImage.cgImage)
        #expect(image.width == 1080)
        #expect(image.height == 1920)
    }
}
