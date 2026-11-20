//
//  FeedModelTests.swift
//  wristbandTests
//
//  F7-02: FeedItem name fallbacks, initials, note trimming and wristband mapping.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("FeedModel")
struct FeedModelTests {

    private func item(display: String? = "Maya Chen", username: String? = "maya", note: String? = nil) -> FeedItem {
        let base = FeedFixtures.items()[0]
        return FeedItem(
            id: base.id, ownerID: base.ownerID, ownerDisplayName: display, ownerUsername: username,
            score: 9, note: note, createdAt: base.createdAt, event: base.event
        )
    }

    @Test("name falls back to username, then Someone; blanks count as missing")
    func nameFallback() {
        #expect(item().ownerName == "Maya Chen")
        #expect(item(display: "  ").ownerName == "maya")
        #expect(item(display: nil, username: nil).ownerName == "Someone")
        #expect(item(display: " ", username: "\n").ownerName == "Someone")
    }

    @Test("first name is the first word")
    func firstName() {
        #expect(item().ownerFirstName == "Maya")
        #expect(item(display: nil, username: "dev").ownerFirstName == "dev")
    }

    @Test("initials use the first letter of the first two words")
    func initials() {
        #expect(item().initials == "MC")
        #expect(item(display: "dev").initials == "D")
        #expect(item(display: "Sam Okafor Jr").initials == "SO")
    }

    @Test("a blank note is nil, a real note is trimmed")
    func note() {
        #expect(item(note: "  ").trimmedNote == nil)
        #expect(item(note: nil).trimmedNote == nil)
        #expect(item(note: " Loud. ").trimmedNote == "Loud.")
    }

    @Test("wristband maps the event and has no serial")
    func wristband() {
        let feedItem = item()
        let band = feedItem.wristband
        #expect(band.eventName == "Night Fever")
        #expect(band.venueName == "Rogers Place")
        #expect(band.date == feedItem.event.startsAt)
        #expect(band.score == 9)
        #expect(band.serial == nil)
    }

    @Test("scope titles")
    func scopeTitles() {
        #expect(FeedScope.allCases.map(\.title) == ["Friends", "Everyone"])
    }
}
