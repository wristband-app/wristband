//
//  FeedTimeTests.swift
//  wristbandTests
//
//  F7-02: the short and spoken relative times on feed cards.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("FeedTime")
struct FeedTimeTests {

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let locale = Locale(identifier: "en_US_POSIX")
    /// Wednesday 2026-11-18 12:00 UTC.
    private static let now = ISO8601DateFormatter().date(from: "2026-11-18T12:00:00Z")!

    private func label(secondsAgo: TimeInterval) -> String {
        FeedTime.label(for: Self.now.addingTimeInterval(-secondsAgo), now: Self.now, calendar: Self.utc, locale: Self.locale)
    }

    private func spoken(secondsAgo: TimeInterval) -> String {
        FeedTime.spokenLabel(for: Self.now.addingTimeInterval(-secondsAgo), now: Self.now, calendar: Self.utc, locale: Self.locale)
    }

    @Test("under a minute is now", arguments: [0.0, 30, 59])
    func justNow(seconds: TimeInterval) {
        #expect(label(secondsAgo: seconds) == "now")
        #expect(spoken(secondsAgo: seconds) == "just now")
    }

    @Test("a future date from clock skew is now")
    func future() {
        #expect(label(secondsAgo: -300) == "now")
        #expect(spoken(secondsAgo: -300) == "just now")
    }

    @Test("minutes up to 59")
    func minutes() {
        #expect(label(secondsAgo: 60) == "1m")
        #expect(spoken(secondsAgo: 60) == "1 minute ago")
        #expect(label(secondsAgo: 59 * 60) == "59m")
        #expect(spoken(secondsAgo: 12 * 60) == "12 minutes ago")
    }

    @Test("hours up to 23")
    func hours() {
        #expect(label(secondsAgo: 3_600) == "1h")
        #expect(spoken(secondsAgo: 3_600) == "1 hour ago")
        #expect(label(secondsAgo: 23 * 3_600) == "23h")
        #expect(spoken(secondsAgo: 2 * 3_600) == "2 hours ago")
    }

    @Test("25 hours and 6 days show the weekday")
    func weekday() {
        #expect(label(secondsAgo: 25 * 3_600) == "Tue")
        #expect(spoken(secondsAgo: 25 * 3_600) == "Tuesday")
        #expect(label(secondsAgo: 6 * 86_400) == "Thu")
        #expect(spoken(secondsAgo: 6 * 86_400) == "Thursday")
    }

    @Test("7 days earlier in the same year shows month and day")
    func sameYear() {
        #expect(label(secondsAgo: 7 * 86_400) == "Nov 11")
        #expect(spoken(secondsAgo: 7 * 86_400) == "November 11")
    }

    @Test("a previous year includes the year")
    func previousYear() {
        let date = ISO8601DateFormatter().date(from: "2025-08-08T12:00:00Z")!
        #expect(FeedTime.label(for: date, now: Self.now, calendar: Self.utc, locale: Self.locale) == "Aug 8, 2025")
        #expect(FeedTime.spokenLabel(for: date, now: Self.now, calendar: Self.utc, locale: Self.locale) == "August 8, 2025")
    }
}
