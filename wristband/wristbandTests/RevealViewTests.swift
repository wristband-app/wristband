//
//  RevealViewTests.swift
//  wristbandTests
//
//  The Reveal line says which band it is and where it ranks.
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("RevealView")
struct RevealViewTests {

    @Test("the line says which band it is and where it ranks")
    func revealLine() throws {
        let stack = ProfileFixtures.wristbands()
        let second = WristbandRanking.ranked(stack)[1]
        var new = second.wristband
        new = Wristband(eventName: new.eventName, venueName: new.venueName, date: new.date,
                        score: new.score, serial: nil, eventID: second.event.id)
        #expect(RevealCopy.line(for: new, in: stack)
                == "Night Fever is band number 11.\nIt's your second-best night so far.")
        #expect(RevealCopy.line(for: second.wristband, in: stack).hasPrefix("Night Fever is updated."))
        #expect(RevealCopy.line(for: new, in: [second]) == "Night Fever is where it starts.")
        #expect(RevealCopy.line(for: new, in: []) == "Night Fever is yours.")
    }
}
