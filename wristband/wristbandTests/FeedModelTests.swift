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

    // MARK: Cards

    private func post(_ index: Int, _ name: String, score: Int?, note: String? = nil, event: Int) -> FeedPost {
        .community(FeedItem(
            id: UUID(), ownerID: UUID(), ownerDisplayName: name, ownerUsername: nil, score: score, note: note,
            createdAt: Date(timeIntervalSince1970: Double(1_000 - index)), event: FeedFixtures.items()[event].event
        ))
    }

    @Test("posts about one show share a card in the newest one's place")
    func grouping() throws {
        let posts = [
            post(0, "Maya Chen", score: 9, event: 0),
            post(1, "Priya Nair", score: 7, event: 1),
            post(2, "Dev Patel", score: 10, note: "Loud.", event: 0),
            // The first show already has a card with people on it, so only the other one stays.
            .artist(ArtistPost(event: FeedFixtures.items()[0].event, createdAt: .now, average: nil, photos: [])),
            .artist(ArtistPost(event: FeedFixtures.items()[2].event, createdAt: .now, average: nil, photos: [])),
            post(3, "Sam Okafor", score: nil, event: 0),
        ]
        let cards = FeedCard.grouped(posts)
        #expect(cards.count == 3)
        guard case .show(let show) = cards[0], case .show(let single) = cards[1], case .artist = cards[2] else {
            Issue.record("unexpected cards \(cards)")
            return
        }
        #expect(show.names == "Maya, Dev and Sam")
        #expect(show.average == "9.5")
        // The one with something to say speaks for the card, whoever was first.
        #expect(show.lead.ownerName == "Dev Patel")
        #expect(single.names == "Priya Nair")
        #expect(single.average == nil)
    }

    @Test("four or more people are counted")
    func manyNames() {
        let posts = ["Maya", "Dev", "Sam", "Ana", "Priya"].enumerated().map { post($0.offset, $0.element, score: 9, event: 0) }
        guard case .show(let show)? = FeedCard.grouped(posts).first else { return }
        #expect(show.names == "Maya, Dev and 3 more")
        #expect(show.average == "9")
    }

    @Test("the question names the night it means")
    func overline() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-11-08T09:00:00Z")) // a Sunday
        func overline(hoursAgo: Double) -> String {
            LastNight.overline(for: now.addingTimeInterval(-hoursAgo * 3_600), now: now, calendar: calendar)
        }
        #expect(overline(hoursAgo: 8) == "Tonight")
        #expect(overline(hoursAgo: 14) == "Last night")
        #expect(overline(hoursAgo: 38) == "On Friday")
    }
}
