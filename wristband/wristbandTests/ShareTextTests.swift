import Testing
import Foundation
@testable import wristband

struct ShareTextTests {
    private func header(_ username: String?, _ displayName: String?) -> FriendHeader {
        FriendHeader(userID: UUID(), username: username, displayName: displayName, city: nil)
    }

    @Test func eventText() {
        let event = Event(id: UUID(), name: "Night Fever", venueName: "Rogers Place", venueCity: "Edmonton",
                          startsAt: Date(timeIntervalSince1970: 1_794_000_000), year: 2026, source: "t", sourceId: "t")
        let text = ShareText.event(event, locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
        #expect(text == "Night Fever at Rogers Place, Nov 6, 2026. On Wristband.")
    }

    @Test func personText() {
        #expect(ShareText.person(header("maya", "Maya Lee")) == "Maya Lee (@maya) on Wristband.")
        #expect(ShareText.person(header(nil, "Maya Lee")) == "Maya Lee on Wristband.")
        #expect(ShareText.person(header("maya", nil)) == "@maya on Wristband.")
        #expect(ShareText.person(header("maya", "   ")) == "@maya on Wristband.")
        #expect(ShareText.person(header(nil, nil)) == "Someone on Wristband.")
    }
}
