//
//  BandStyleTests.swift
//  wristbandTests
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("Band style")
struct BandStyleTests {

    /// Pinned: if this changes, every show in the app changes colour overnight.
    @Test("a show keeps its colour and pattern between launches")
    func pinned() throws {
        let id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let other = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        #expect(BandStyle(eventID: id) == BandStyle(eventID: id))
        #expect(BandStyle(eventID: id) != BandStyle(eventID: other))
        #expect(BandStyle(seed: "wristband") == BandStyle(hue: .yellow, pattern: .lines))
    }

    @Test("many shows use every colour and pattern about evenly")
    func spread() {
        let styles = (0..<3600).map { BandStyle(seed: "show-\($0)") }
        for hue in BandStyle.Hue.allCases {
            #expect((450...750).contains(styles.filter { $0.hue == hue }.count))
        }
        for pattern in BandStyle.Pattern.allCases {
            #expect((450...750).contains(styles.filter { $0.pattern == pattern }.count))
        }
    }

    @Test("a band without an event ID still has a steady style")
    func fallback() {
        let band = Wristband(eventName: "Night Fever", venueName: "Midway", date: .now, score: nil, serial: nil)
        #expect(band.style == BandStyle(seed: "Night FeverMidway"))
    }
}
