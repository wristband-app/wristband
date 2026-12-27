//
//  FriendProfileModelTests.swift
//  wristbandTests
//
//  F7-05: header text rules, "in common" matching and friend stats.
//

import Testing
import Foundation
@testable import wristband

@Suite("FriendProfileModel")
struct FriendProfileModelTests {

    private func header(name: String? = nil, username: String? = nil, city: String? = nil) -> FriendHeader {
        FriendHeader(userID: UUID(), username: username, displayName: name, city: city)
    }

    private func event(_ name: String, day: Int, id: UUID = UUID()) -> Event {
        Event(id: id, name: name, venueName: "V", venueCity: nil,
              startsAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(day) * 86_400),
              year: 2026, source: "t", sourceId: name)
    }

    private func band(_ event: Event, score: Int) -> ProfileWristband {
        ProfileWristband(id: UUID(), score: score, serial: 1, event: event)
    }

    // MARK: Header

    @Test("name falls back from display name to username to Someone; blanks count as empty")
    func nameFallbacks() {
        #expect(header(name: "Maya Chen", username: "maya").name == "Maya Chen")
        #expect(header(name: "  ", username: "maya").name == "maya")
        #expect(header(name: nil, username: "\n").name == "Someone")
    }

    @Test("initials, first name, handle and wristbands title")
    func derivedText() {
        let maya = header(name: "Maya Chen", username: "mayac")
        #expect(maya.initials == "MC")
        #expect(maya.firstName == "Maya")
        #expect(maya.handle == "@mayac")
        #expect(maya.wristbandsTitle(hasCommon: false) == "Maya's nights")
        #expect(maya.wristbandsTitle(hasCommon: true) == "More of Maya's nights")
        #expect(header(name: "maya").initials == "M")
        #expect(header(name: "Maya").handle == nil)
    }

    @Test("subtitle joins city and follows you; nil when both are empty")
    func subtitles() {
        #expect(header(city: "Edmonton").subtitle(followsYou: true) == "Edmonton · follows you")
        #expect(header(city: "Edmonton").subtitle(followsYou: false) == "Edmonton")
        #expect(header(city: " ").subtitle(followsYou: true) == "follows you")
        #expect(header(city: nil).subtitle(followsYou: false) == nil)
    }

    @Test("init(ref:) seeds from the reference with no city")
    func seededFromRef() {
        let ref = FriendRef(id: UUID(), displayName: "Dev Patel", username: "dev")
        let seeded = FriendHeader(ref: ref)
        #expect(seeded.userID == ref.id)
        #expect(seeded.name == "Dev Patel")
        #expect(seeded.city == nil)
    }

    @Test("init(ref:) keeps the reference's avatar URL")
    func seededAvatar() {
        let url = URL(string: "https://example.com/a.jpg")
        let ref = FriendRef(id: UUID(), displayName: "Dev Patel", username: "dev", avatarURL: url)
        #expect(FriendHeader(ref: ref).avatarURL == url)
    }

    // MARK: Common

    @Test("common matches by event id only, not by name")
    func matchesById() {
        let shared = event("Night Fever", day: 1)
        let sameNameOtherNight = event("Night Fever", day: 2)
        let result = FriendInsights.common(
            mine: [band(shared, score: 9)],
            theirs: [band(shared, score: 10), band(sameNameOtherNight, score: 8)]
        )
        #expect(result.map(\.event.id) == [shared.id])
    }

    @Test("common carries both scores")
    func bothScores() {
        let shared = event("A", day: 1)
        let result = FriendInsights.common(mine: [band(shared, score: 9)], theirs: [band(shared, score: 10)])
        #expect(result.first?.theirScore == 10)
        #expect(result.first?.myScore == 9)
    }

    @Test("common is newest first, ties broken by name")
    func ordering() {
        let old = event("Old", day: 1)
        let newer = event("Newer", day: 5)
        let tieB = event("B", day: 3)
        let tieA = event("A", day: 3)
        let all = [old, newer, tieB, tieA]
        let result = FriendInsights.common(mine: all.map { band($0, score: 5) }, theirs: all.map { band($0, score: 6) })
        #expect(result.map(\.event.name) == ["Newer", "A", "B", "Old"])
    }

    @Test("common is empty when either side is empty")
    func emptySides() {
        let shared = event("A", day: 1)
        #expect(FriendInsights.common(mine: [], theirs: [band(shared, score: 1)]).isEmpty)
        #expect(FriendInsights.common(mine: [band(shared, score: 1)], theirs: []).isEmpty)
    }

    @Test("fixtures give four in common, and Cassette Hearts does not match by name")
    func fixtureCommon() {
        let result = FriendInsights.common(mine: ProfileFixtures.wristbands(), theirs: FriendFixtures.wristbands())
        #expect(result.map(\.event.name) == ["Night Fever", "Folk Fest · Day 2", "Glass Coast", "Big Quiet"])
        #expect(result.first?.theirScore == 10)
        #expect(result.first?.myScore == 9)
    }

    // MARK: Stats

    @Test("stats count shows, average in tenths and pass in-common through")
    func statsValues() {
        let bands = [8, 9, 8].map { band(event("E\($0)", day: $0), score: $0 + 0) }
        let stats = FriendInsights.stats(theirs: bands, commonCount: 2)
        #expect(stats.shows == 3)
        #expect(stats.averageText == "8.3")
        #expect(stats.inCommon == 2)
    }

    @Test("stats average is a dash with no wristbands")
    func statsEmpty() {
        let stats = FriendInsights.stats(theirs: [], commonCount: 0)
        #expect(stats == FriendStats(shows: 0, averageText: "–", inCommon: 0))
    }

    @Test func aTowerKeepsTheShowsYouShareInColourWhenItRunsOutOfRoom() {
        let mine = ProfileFixtures.wristbands()
        let oldest = mine.min { $0.event.startsAt < $1.event.startsAt }!
        let tower = FriendInsights.tower(of: mine, shared: [oldest.event.id], limit: 3)
        #expect(tower.count == 3)
        #expect(tower.first?.id == oldest.id)
        #expect(tower.map { $0.style != nil } == [true, false, false])
    }

    @Test func theSummaryLeavesOutAMissingAverage() {
        #expect(FriendStats(shows: 31, averageText: "8.6", inCommon: 5).summary == "31 shows · 8.6 average")
        #expect(FriendStats(shows: 1, averageText: "–", inCommon: 0).summary == "1 show")
    }
}
