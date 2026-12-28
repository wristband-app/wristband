//
//  ReadyStepViewModelTests.swift
//  wristbandTests
//
//  F9-07: query composition (city, fill from anywhere, logged exclusion) and failure paths.
//

import Testing
import Foundation
@testable import wristband

private final class StubReadyReader: ReadyEventsReader, @unchecked Sendable {
    struct Failure: Error {}
    struct Query: Equatable { let start: Date; let end: Date; let city: String? }

    var profileResult: Result<ReadyProfile, Failure>
    var localEvents: [Event] = []
    var anywhereEvents: [Event] = []
    var loggedResult: Result<Set<UUID>, Failure> = .success([])
    var eventsFail = false
    private(set) var queries: [Query] = []

    init(profile: Result<ReadyProfile, Failure>) { profileResult = profile }

    func configure(local: [Event] = [], anywhere: [Event] = [], logged: Result<Set<UUID>, Failure> = .success([]), eventsFail: Bool = false) {
        localEvents = local; anywhereEvents = anywhere; loggedResult = logged; self.eventsFail = eventsFail
    }

    func profile() async throws -> ReadyProfile { try profileResult.get() }

    func pastEvents(from start: Date, to end: Date, city: String?, limit: Int) async throws -> [Event] {
        queries.append(Query(start: start, end: end, city: city))
        if eventsFail { throw Failure() }
        return city == nil ? anywhereEvents : localEvents
    }

    func myLoggedEventIDs() async throws -> Set<UUID> { try loggedResult.get() }
    func hasPlans() async throws -> Bool { false }
}

@MainActor
@Suite("ReadyStepViewModel")
struct ReadyStepViewModelTests {

    private func event(_ name: String) -> Event {
        Event(id: UUID(), name: name, venueName: "V", venueCity: nil, startsAt: .now,
              year: 2026, source: "seed", sourceId: name)
    }

    private func loadedEvents(_ viewModel: ReadyStepViewModel) -> [Event]? {
        if case .loaded(let events) = viewModel.phase { return events }
        return nil
    }

    @Test("with a city: local first, filled from anywhere, logged removed")
    func cityFill() async {
        let (a, b, c, d) = (event("a"), event("b"), event("c"), event("d"))
        let reader = StubReadyReader(profile: .success(ReadyProfile(city: "Edmonton")))
        reader.configure(local: [a], anywhere: [a, b, c, d], logged: .success([b.id]))
        let viewModel = ReadyStepViewModel(reader: reader)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        await viewModel.load(now: now)

        #expect(loadedEvents(viewModel)?.map(\.name) == ["a", "c", "d"])
        let queries = reader.queries
        #expect(Set(queries.compactMap(\.city)) == ["Edmonton"])
        #expect(queries.count == 2 && queries.contains { $0.city == nil })
        #expect(queries.allSatisfy { $0.end == now && $0.start == now.addingTimeInterval(-90 * 86_400) })
    }

    @Test("no or empty city makes only the anywhere query")
    func noCity() async {
        for city in [nil, "  "] as [String?] {
            let reader = StubReadyReader(profile: .success(ReadyProfile(city: city)))
            reader.configure(anywhere: [event("a")])
            let viewModel = ReadyStepViewModel(reader: reader)
            await viewModel.load()
            #expect(await reader.queries.map(\.city) == [nil])
        }
    }

    @Test("failed logged read offers nothing, so a log can't be overwritten; failed events read gives empty; failed profile runs anywhere")
    func failures() async {
        let a = event("a")
        let reader = StubReadyReader(profile: .success(ReadyProfile()))
        reader.configure(anywhere: [a], logged: .failure(.init()))
        let viewModel = ReadyStepViewModel(reader: reader)
        await viewModel.load()
        #expect(loadedEvents(viewModel) == [])

        reader.configure(eventsFail: true)
        await viewModel.load()
        #expect(loadedEvents(viewModel) == [])

        let noProfile = StubReadyReader(profile: .failure(.init()))
        noProfile.configure(anywhere: [a])
        let other = ReadyStepViewModel(reader: noProfile)
        await other.load()
        #expect(loadedEvents(other) == [a])
        #expect(await noProfile.queries.map(\.city) == [nil])
    }

    // MARK: Collecting

    private final class StubWriter: WristbandWriter, @unchecked Sendable {
        var failing: Set<UUID> = []
        private(set) var saved: [LogDraft] = []
        func save(_ draft: LogDraft) async throws {
            if failing.contains(draft.eventID) { throw StubReadyReader.Failure() }
            saved.append(draft)
        }
    }

    private func collector(_ writer: StubWriter) -> ReadyStepViewModel {
        ReadyStepViewModel(reader: StubReadyReader(profile: .success(ReadyProfile())), writer: writer, currentUserID: { nil })
    }

    @Test("collects what is picked, unrated, in the order it was tapped")
    func collects() async {
        let writer = StubWriter()
        let viewModel = collector(writer)
        let (a, b, c) = (event("a"), event("b"), event("c"))
        [b, a, c, a].forEach(viewModel.toggle)
        #expect(viewModel.picked == [b, c])
        #expect(await viewModel.collect() == 2)
        #expect(writer.saved.map(\.eventID) == [b.id, c.id])
        #expect(writer.saved.allSatisfy { $0.score == nil && $0.visibility == .friends })
    }

    @Test("a show that couldn't be saved stays picked and can be tried again")
    func collectFailureKeepsThePick() async {
        let writer = StubWriter()
        let viewModel = collector(writer)
        let (a, b) = (event("a"), event("b"))
        [a, b].forEach(viewModel.toggle)
        writer.failing = [a.id]
        #expect(await viewModel.collect() == nil)
        #expect(viewModel.picked == [a])
        #expect(viewModel.toast != nil)
        writer.failing = []
        #expect(await viewModel.collect() == 1)
        #expect(writer.saved.map(\.eventID) == [b.id, a.id])
    }

    @Test("finishing onboarding starts the checklist and remembers the shows it offered")
    func startsChecklist() async throws {
        let (userID, a) = (UUID(), event("a"))
        let store = ChecklistStore(defaults: try #require(UserDefaults(suiteName: "ReadyStep-\(UUID().uuidString)")))
        let reader = StubReadyReader(profile: .success(ReadyProfile()))
        reader.configure(anywhere: [a])
        let viewModel = ReadyStepViewModel(reader: reader, writer: StubWriter(), currentUserID: { userID }, checklists: store)
        await viewModel.load()
        #expect(store.load(for: userID) == nil)
        viewModel.startChecklist()
        #expect(store.load(for: userID)?.offered == [a.id])
    }

    @Test("picking nothing collects nothing")
    func collectNone() async {
        #expect(await collector(StubWriter()).collect() == 0)
    }
}
