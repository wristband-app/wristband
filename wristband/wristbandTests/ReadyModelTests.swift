//
//  ReadyModelTests.swift
//  wristbandTests
//
//  Show selection and the button's wording.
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

    @Test("pick puts local first, dedupes, drops logged and caps at five")
    func pick() {
        let a = event("a"), b = event("b"), c = event("c"), rest = ["d", "e", "f", "g"].map { event($0) }
        let picked = ReadyModel.pick(local: [a, b], anywhere: [b, c] + rest, logged: [c.id])
        #expect(picked.map(\.name) == ["a", "b", "d", "e", "f"])
    }

    @Test("pick returns fewer when data is short")
    func pickShort() {
        let a = event("a")
        #expect(ReadyModel.pick(local: [], anywhere: [a], logged: []) == [a])
        #expect(ReadyModel.pick(local: [], anywhere: [a], logged: [a.id]).isEmpty)
    }

    @Test("the button counts what you picked")
    func cta() {
        #expect([0, 1, 4].map(ReadyModel.ctaTitle) == ["None of these", "Collect 1 wristband", "Collect 4 wristbands"])
    }
}
