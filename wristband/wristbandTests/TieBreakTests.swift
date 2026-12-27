//
//  TieBreakTests.swift
//  wristbandTests
//

import Testing
import Foundation
@testable import wristband

@MainActor private final class FakeTieWriter: TieBreakWriting {
    private(set) var placed: [UUID: Double] = [:]
    let fails: Bool
    init(fails: Bool = false) { self.fails = fails }
    func place(wristbandID: UUID, at order: Double) async throws {
        if fails { throw ProfileReaderError.notConfigured }
        placed[wristbandID] = order
    }
}

private struct OpenStackReader: ProfileReader {
    let items: [ProfileWristband]
    func myProfile() async throws -> ProfileHeader { ProfileFixtures.header }
    func myWristbands() async throws -> [ProfileWristband] { items }
    func myFollowCounts() async throws -> FollowCounts { FollowCounts(followers: 0, following: 0) }
}

@MainActor
@Suite("Settling a tie")
struct TieBreakTests {

    private func item(_ name: String, score: Int?, day: Int, tieBreak: TieBreak = .open) -> ProfileWristband {
        let event = Event(id: UUID(), name: name, venueName: "Venue", venueCity: nil,
                          startsAt: Date(timeIntervalSince1970: TimeInterval(day) * 86_400),
                          year: 2026, source: "test", sourceId: name)
        var item = ProfileWristband(id: UUID(), score: score, serial: day, event: event)
        item.tieBreak = tieBreak
        return item
    }

    private func names(_ items: [ProfileWristband], replacing placed: ProfileWristband) -> [String] {
        WristbandRanking.ranked(items.map { $0.id == placed.id ? placed : $0 }).map(\.event.name)
    }

    @Test("only undecided neighbours with the same rating are offered")
    func offers() {
        #expect(TieBreaker.next(in: [item("A", score: 9, day: 2), item("B", score: 8, day: 1)]) == nil)
        #expect(TieBreaker.next(in: [item("A", score: nil, day: 2), item("B", score: nil, day: 1)]) == nil)
        #expect(TieBreaker.next(in: [item("A", score: 9, day: 2, tieBreak: .unavailable),
                                     item("B", score: 9, day: 1, tieBreak: .unavailable)]) == nil)
        #expect(TieBreaker.next(in: [item("A", score: 9, day: 2, tieBreak: .placed(5)), item("B", score: 9, day: 1)]) == nil)
        let a = item("A", score: 9, day: 2), b = item("B", score: 9, day: 1)
        #expect(TieBreaker.next(in: [b, a]) == TiePair(challenger: a, holder: b))
    }

    @Test("the show just collected is always the one being placed")
    func offersForEvent() {
        let a = item("A", score: 9, day: 3), b = item("B", score: 9, day: 2), c = item("C", score: 7, day: 1)
        #expect(TieBreaker.next(in: [a, b, c], for: b.event.id) == TiePair(challenger: b, holder: a))
        #expect(TieBreaker.next(in: [a, b, c], for: c.event.id) == nil)
    }

    @Test("the answer moves the challenger next to the holder and nobody else")
    func placement() throws {
        let a = item("A", score: 9, day: 4), b = item("B", score: 9, day: 3), c = item("C", score: 9, day: 2)
        let top = item("Top", score: 10, day: 1)
        let items = [a, b, c, top]
        let first = try #require(TieBreaker.next(in: items))
        #expect(names(items, replacing: TieBreaker.settled(first, winner: a.id, in: items)) == ["Top", "A", "B", "C"])
        #expect(names(items, replacing: TieBreaker.settled(first, winner: b.id, in: items)) == ["Top", "B", "A", "C"])
        #expect(names(items, replacing: TieBreaker.settled(first, winner: nil, in: items)) == ["Top", "A", "B", "C"])

        let middle = TiePair(challenger: c, holder: b)
        #expect(names(items, replacing: TieBreaker.settled(middle, winner: c.id, in: items)) == ["Top", "A", "C", "B"])
        let last = TiePair(challenger: b, holder: c)
        #expect(names(items, replacing: TieBreaker.settled(last, winner: c.id, in: items)) == ["Top", "A", "C", "B"])
    }

    @Test("every answer settles a pair, so the questions run out")
    func terminates() {
        var items = (1...6).map { item("\($0)", score: 8, day: $0) }
        var asked = 0
        while let pair = TieBreaker.next(in: items), asked < 20 {
            let placed = TieBreaker.settled(pair, winner: asked.isMultiple(of: 2) ? pair.holder.id : nil, in: items)
            items = items.map { $0.id == placed.id ? placed : $0 }
            asked += 1
        }
        #expect(asked < 6)
    }

    @Test("the line says where both shows land")
    func line() throws {
        let a = item("Night Fever", score: 9, day: 3), b = item("Folk Fest", score: 9, day: 2)
        let items = [a, b, item("Top", score: 10, day: 1)]
        let pair = try #require(TieBreaker.next(in: items))
        #expect(TieBreaker.line(pair, winner: nil, in: items) == "Tap one.")
        #expect(TieBreaker.line(pair, winner: a.id, in: items) == "Night Fever goes in at number 2.")
        #expect(TieBreaker.line(pair, winner: b.id, in: items) == "Folk Fest holds number 2. Night Fever is number 3.")
    }

    @Test("Ranked reorders at once, saves one row, and puts it back when the save fails", arguments: [false, true])
    func settle(fails: Bool) async throws {
        let a = item("A", score: 9, day: 3), b = item("B", score: 9, day: 2)
        let writer = FakeTieWriter(fails: fails)
        let model = LineupViewModel(source: ProfileViewModel(reader: OpenStackReader(items: [a, b])), tieWriter: writer)
        await model.load()
        await model.settle(try #require(model.tie), winner: b.id)
        #expect(model.rows.map(\.item.event.name) == (fails ? ["A", "B"] : ["B", "A"]))
        #expect((model.tie == nil) == !fails)
        #expect((model.source.toast != nil) == fails)
        #expect(writer.placed.keys.sorted { $0.uuidString < $1.uuidString } == (fails ? [] : [a.id]))
    }
}

@MainActor
@Suite("Who were you with")
struct CompanionTests {

    private struct Store: CompanionStoring {
        var people: [PersonResult] = []
        var picked: Set<UUID> = []
        var fails = false
        func options(eventID: UUID) async throws -> (people: [PersonResult], picked: Set<UUID>) {
            if fails { throw WristbandWriterError.notConfigured }
            return (people, picked)
        }
        func companions(eventID: UUID) async throws -> [PersonResult] { people }
        func save(_ ids: Set<UUID>, eventID: UUID) async throws {}
    }

    private func person(_ name: String) -> PersonResult {
        PersonResult(id: UUID(), username: name, displayName: name, avatarURL: nil, city: nil)
    }

    @Test("picked people come first and the draft carries the new set")
    func picks() async {
        let maya = person("Maya"), dev = person("Dev"), event = ProfileFixtures.wristbands()[0].event
        let vm = LogSheetViewModel()
        await vm.loadCompanions(eventID: event.id, from: Store(people: [dev, maya], picked: [maya.id]))
        #expect(vm.people.map(\.name) == ["Maya", "Dev"])
        vm.toggleCompanion(dev.id)
        vm.toggleCompanion(maya.id)
        #expect(vm.makeDraft(for: event).companions == [dev.id])
    }

    @Test("a picker that never loaded leaves the stored people alone")
    func notLoaded() async {
        let event = ProfileFixtures.wristbands()[0].event
        for store in [Store(fails: true), Store()] {
            let vm = LogSheetViewModel()
            await vm.loadCompanions(eventID: event.id, from: store)
            #expect(vm.people.isEmpty)
            #expect(vm.makeDraft(for: event).companions == nil)
        }
    }
}
