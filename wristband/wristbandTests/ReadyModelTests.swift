//
//  ReadyModelTests.swift
//  wristbandTests
//
//  F9-07: show selection, greeting name and date wording.
//

import Testing
import Foundation
@testable import wristband

@Suite("ReadyModel")
struct ReadyModelTests {

    private func event(_ name: String, at date: Date = .now) -> Event {
        Event(id: UUID(), name: name, venueName: "V", venueCity: nil, startsAt: date,
              year: 2026, source: "seed", sourceId: name)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test("pick puts local first, dedupes, drops logged and caps at 3")
    func pick() {
        let a = event("a"), b = event("b"), c = event("c"), d = event("d"), e = event("e")
        let picked = ReadyModel.pick(local: [a, b], anywhere: [b, c, d, e], logged: [c.id])
        #expect(picked.map(\.name) == ["a", "b", "d"])
    }

    @Test("pick returns fewer than 3 when data is short")
    func pickShort() {
        let a = event("a")
        #expect(ReadyModel.pick(local: [], anywhere: [a], logged: []) == [a])
        #expect(ReadyModel.pick(local: [], anywhere: [a], logged: [a.id]).isEmpty)
    }

    @Test("greetingName uses the first word, then the username, then nil")
    func greeting() {
        #expect(ReadyModel.greetingName(displayName: "Maya Chen", username: "mayac") == "Maya")
        #expect(ReadyModel.greetingName(displayName: "  ", username: " mayac ") == "mayac")
        #expect(ReadyModel.greetingName(displayName: nil, username: nil) == nil)
    }

    @Test("whenLabel and spokenWhen")
    func when() {
        let now = date(2026, 11, 21, 20)
        #expect(ReadyModel.whenLabel(for: date(2026, 11, 20, 21), now: now, calendar: calendar) == "Last night")
        #expect(ReadyModel.whenLabel(for: date(2026, 11, 21, 9), now: now, calendar: calendar) == "Tonight")
        #expect(ReadyModel.whenLabel(for: date(2026, 10, 31), now: now, calendar: calendar) == "Oct 31")
        #expect(ReadyModel.whenLabel(for: date(2025, 10, 31), now: now, calendar: calendar) == "Oct 31, 2025")
        #expect(ReadyModel.spokenWhen(for: date(2026, 10, 31), now: now, calendar: calendar) == "October 31")
        #expect(ReadyModel.spokenWhen(for: date(2026, 11, 20, 21), now: now, calendar: calendar) == "last night")
    }
}
