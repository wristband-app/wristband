//
//  WristbandDetailModelTests.swift
//  wristbandTests
//
//  F5-02: rank ordering, stat-cell text and the "With" line.
//

import Testing
import Foundation
@testable import wristband

@Suite("Wristband detail model")
struct WristbandDetailModelTests {

    private func item(score: Int, day: Int, serial: Int) -> ProfileWristband {
        let event = Event(
            id: UUID(), name: "Show", venueName: "Venue", venueCity: nil,
            startsAt: Date(timeIntervalSince1970: TimeInterval(day) * 86_400),
            year: 2026, source: "test", sourceId: "\(serial)"
        )
        return ProfileWristband(id: UUID(), score: score, serial: serial, event: event)
    }

    // MARK: Rank

    @Test("higher score ranks first")
    func scoreFirst() {
        let low = item(score: 6, day: 5, serial: 3), high = item(score: 9, day: 1, serial: 1)
        #expect(WristbandRanking.rank(of: high.id, in: [low, high]) == WristbandRank(position: 1, total: 2))
        #expect(WristbandRanking.rank(of: low.id, in: [low, high])?.position == 2)
    }

    @Test("equal score: newer show first, then higher serial")
    func tiebreaks() {
        let older = item(score: 8, day: 1, serial: 9), newer = item(score: 8, day: 2, serial: 1)
        #expect(WristbandRanking.rank(of: newer.id, in: [older, newer])?.position == 1)
        let lowSerial = item(score: 8, day: 3, serial: 1), highSerial = item(score: 8, day: 3, serial: 2)
        #expect(WristbandRanking.rank(of: highSerial.id, in: [lowSerial, highSerial])?.position == 1)
    }

    @Test("unknown id is nil, a single item is 1 of 1, score 0 ranks last")
    func edges() {
        let only = item(score: 5, day: 1, serial: 1), zero = item(score: 0, day: 9, serial: 2)
        #expect(WristbandRanking.rank(of: UUID(), in: [only]) == nil)
        let rank = WristbandRanking.rank(of: only.id, in: [only])
        #expect(rank?.valueText == "#1")
        #expect(rank?.captionText == "of 1 all time")
        #expect(WristbandRanking.rank(of: zero.id, in: [zero, only])?.position == 2)
    }

    // MARK: Stat text

    @Test("average: loading, shown, hidden under 3 ratings, unavailable")
    func averageText() {
        #expect(DetailStatText.average(.loading).value == "—")
        let shown = DetailStatText.average(.loaded(EventScore(avg: 8.7, count: 3, buckets: [])))
        #expect(shown.value == "8.7")
        #expect(shown.caption == "everyone's average")
        let hidden = DetailStatText.average(.loaded(EventScore(avg: 9, count: 2, buckets: [])))
        #expect(hidden.value == "—")
        #expect(hidden.caption == "2 ratings · score at 3")
        let failed = DetailStatText.average(.unavailable)
        #expect(failed.value == "—")
        #expect(failed.caption == "everyone's average")
    }

    @Test("friends: counts, singular caption, loading and unavailable")
    func friendsText() {
        func entries(_ count: Int) -> [FriendWristbandEntry] {
            (0..<count).map { FriendWristbandEntry(ownerID: UUID(), displayName: "F\($0)", username: "f", avatarURL: nil, score: 8, note: nil) }
        }
        #expect(DetailStatText.friends(.loaded(entries(0))).caption == "friends there")
        #expect(DetailStatText.friends(.loaded(entries(0))).value == "0")
        #expect(DetailStatText.friends(.loaded(entries(1))).caption == "friend there")
        #expect(DetailStatText.friends(.loaded(entries(5))).value == "5")
        #expect(DetailStatText.friends(.loading).value == "—")
        #expect(DetailStatText.friends(.unavailable).value == "—")
    }

    // MARK: With

    @Test("names line")
    func namesLine() {
        #expect(WithNames.text([]) == nil)
        #expect(WithNames.text(["Maya"]) == "Maya")
        #expect(WithNames.text(["Maya Chen", "Dev"]) == "Maya and Dev")
        #expect(WithNames.text(["Maya", "Dev", "Sam"]) == "Maya, Dev and Sam")
        #expect(WithNames.text(["Maya", "Dev", "Sam", "Lee", "Jo"]) == "Maya, Dev and 3 others")
    }

    @Test("initials")
    func initials() {
        #expect(WithNames.initials("Maya Chen") == "MC")
        #expect(WithNames.initials("dev") == "D")
        #expect(WithNames.initials("") == "?")
    }
}
