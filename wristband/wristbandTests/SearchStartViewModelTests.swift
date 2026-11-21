//
//  SearchStartViewModelTests.swift
//  wristbandTests
//
//  Unit tests for SearchStartViewModel (F2-02).
//  Uses StubEventsReader (from EventsStoreTests.swift, same module) and a
//  local StubWristbandsReader. No network calls; no Supabase SDK import.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stub

/// In-memory WristbandsReader for unit tests.
private final class StubWristbandsReader: WristbandsReader, @unchecked Sendable {
    var stubbedResult: Set<UUID> = []
    var stubbedError: Error?
    private(set) var callCount = 0
    private(set) var receivedEventIDs: [[UUID]] = []

    func loggedEventIDs(in eventIDs: [UUID]) async throws -> Set<UUID> {
        callCount += 1
        receivedEventIDs.append(eventIDs)
        if let error = stubbedError { throw error }
        return stubbedResult
    }
}

// MARK: - Helpers

private func makeSampleEvent(
    id: UUID = UUID(),
    name: String = "Test Event",
    venueName: String = "Test Venue",
    startsAt: Date = Date(timeIntervalSince1970: 1_743_811_200)
) -> Event {
    Event(
        id: id, name: name, venueName: venueName, venueCity: nil,
        startsAt: startsAt, year: 2026, source: "test", sourceId: "t-\(name)"
    )
}

// MARK: - Suite

@MainActor
@Suite("SearchStartViewModel")
struct SearchStartViewModelTests {

    // MARK: - Happy path

    @Test("load: happy path populates events and loggedEventIDs, clears isLoading and lastError")
    func load_happyPath_populatesEventsAndLoggedIDs() async {
        let eventStub = StubEventsReader()
        let wristbandStub = StubWristbandsReader()
        let loggedID = UUID()
        let events = [
            makeSampleEvent(id: loggedID, name: "Alpha"),
            makeSampleEvent(name: "Beta"),
            makeSampleEvent(name: "Gamma")
        ]
        eventStub.stubbedRecent = events
        wristbandStub.stubbedResult = [loggedID]

        let vm = SearchStartViewModel(
            eventsReader: eventStub,
            wristbandsReader: wristbandStub
        )

        await vm.load()

        #expect(vm.events.count == 3)
        #expect(vm.loggedEventIDs == [loggedID])
        #expect(vm.isLoading == false)
        #expect(vm.lastError == nil)
    }

    // MARK: - Events failure

    @Test("load: events failure sets lastError, leaves events and loggedEventIDs empty, clears isLoading")
    func load_eventsFail_setsLastError() async {
        struct TestError: Error {}
        let eventStub = StubEventsReader()
        let wristbandStub = StubWristbandsReader()
        eventStub.stubbedRecentError = TestError()

        let vm = SearchStartViewModel(
            eventsReader: eventStub,
            wristbandsReader: wristbandStub
        )

        await vm.load()

        #expect(vm.events.isEmpty)
        #expect(vm.lastError == "We couldn't load recent shows.")
        #expect(vm.loggedEventIDs.isEmpty)
        #expect(vm.isLoading == false)
    }

    // MARK: - Wristbands failure (events survive)

    @Test("load: wristbands failure keeps events visible, leaves loggedEventIDs empty, no lastError")
    func load_wristbandsFail_keepsEventsVisible() async {
        struct TestError: Error {}
        let eventStub = StubEventsReader()
        let wristbandStub = StubWristbandsReader()
        let events = [makeSampleEvent(name: "Alpha"), makeSampleEvent(name: "Beta"), makeSampleEvent(name: "Gamma")]
        eventStub.stubbedRecent = events
        wristbandStub.stubbedError = TestError()

        let vm = SearchStartViewModel(
            eventsReader: eventStub,
            wristbandsReader: wristbandStub
        )

        await vm.load()

        #expect(vm.events.count == 3)
        #expect(vm.loggedEventIDs.isEmpty)
        #expect(vm.lastError == nil, "Events loaded fine; wristbands failure must not set lastError")
        #expect(vm.isLoading == false)
    }

    // MARK: - isLoading toggle

    @Test("load: isLoading is false before the call, and false after (synchronous stub)")
    func load_isLoadingToggles() async {
        let eventStub = StubEventsReader()
        let wristbandStub = StubWristbandsReader()
        eventStub.stubbedRecent = [makeSampleEvent()]

        let vm = SearchStartViewModel(
            eventsReader: eventStub,
            wristbandsReader: wristbandStub
        )

        #expect(vm.isLoading == false, "Must start false")
        await vm.load()
        #expect(vm.isLoading == false, "Must be false after completion")
    }

    // MARK: - relativeDay: Tonight

    @Test("relativeDay returns 'Tonight' when date is on the same calendar day as now")
    func relativeDay_returnsTonightForSameDay() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!

        let now = Date(timeIntervalSince1970: 1_763_373_600) // 2025-11-17T10:00:00Z (Monday)
        // Event: same day, 2 hours earlier
        let eventDate = Date(timeIntervalSince1970: 1_763_366_400) // 2025-11-17T08:00:00Z (Monday)

        let vm = SearchStartViewModel(
            eventsReader: StubEventsReader(),
            wristbandsReader: StubWristbandsReader(),
            now: { now },
            calendar: utc
        )

        #expect(vm.relativeDay(for: eventDate) == "Tonight")
    }

    // MARK: - relativeDay: Last night

    @Test("relativeDay returns 'Last night' for the previous calendar day")
    func relativeDay_returnsLastNightForDayBefore() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!

        let now = Date(timeIntervalSince1970: 1_763_373_600) // 2025-11-17T10:00:00Z (Monday)
        let eventDate = Date(timeIntervalSince1970: 1_763_287_200) // 2025-11-16T10:00:00Z (Sunday)

        let vm = SearchStartViewModel(
            eventsReader: StubEventsReader(),
            wristbandsReader: StubWristbandsReader(),
            now: { now },
            calendar: utc
        )

        #expect(vm.relativeDay(for: eventDate) == "Last night")
    }

    // MARK: - relativeDay: Weekday names

    @Test("relativeDay returns full weekday name for two days prior")
    func relativeDay_returnsWeekdayForTwoDaysPrior() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!

        let now = Date(timeIntervalSince1970: 1_763_373_600) // 2025-11-17T10:00:00Z (Monday)
        let eventDate = Date(timeIntervalSince1970: 1_763_200_800) // 2025-11-15T10:00:00Z (Saturday)

        let vm = SearchStartViewModel(
            eventsReader: StubEventsReader(),
            wristbandsReader: StubWristbandsReader(),
            now: { now },
            calendar: utc
        )

        #expect(vm.relativeDay(for: eventDate) == "Saturday")
    }

    @Test("relativeDay returns full weekday name for three days prior")
    func relativeDay_returnsWeekdayForThreeDaysPrior() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!

        let now = Date(timeIntervalSince1970: 1_763_373_600) // 2025-11-17T10:00:00Z (Monday)
        let eventDate = Date(timeIntervalSince1970: 1_763_114_400) // 2025-11-14T10:00:00Z (Friday)

        let vm = SearchStartViewModel(
            eventsReader: StubEventsReader(),
            wristbandsReader: StubWristbandsReader(),
            now: { now },
            calendar: utc
        )

        #expect(vm.relativeDay(for: eventDate) == "Friday")
    }

    @Test("relativeDay returns full weekday name for six days prior")
    func relativeDay_returnsWeekdayForSixDaysPrior() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!

        let now = Date(timeIntervalSince1970: 1_763_373_600) // 2025-11-17T10:00:00Z (Monday)
        let eventDate = Date(timeIntervalSince1970: 1_762_855_200) // 2025-11-11T10:00:00Z (Tuesday)

        let vm = SearchStartViewModel(
            eventsReader: StubEventsReader(),
            wristbandsReader: StubWristbandsReader(),
            now: { now },
            calendar: utc
        )

        #expect(vm.relativeDay(for: eventDate) == "Tuesday")
    }

    // MARK: - isLogged helper

    @Test("isLogged returns true for an event whose id is in loggedEventIDs")
    func isLogged_returnsTrueForLoggedEvent() async {
        let loggedID = UUID()
        let eventStub = StubEventsReader()
        let wristbandStub = StubWristbandsReader()
        eventStub.stubbedRecent = [makeSampleEvent(id: loggedID)]
        wristbandStub.stubbedResult = [loggedID]

        let vm = SearchStartViewModel(
            eventsReader: eventStub,
            wristbandsReader: wristbandStub
        )
        await vm.load()

        let event = vm.events.first!
        #expect(vm.isLogged(event) == true)
    }

    @Test("isLogged returns false for an event not in loggedEventIDs")
    func isLogged_returnsFalseForUnloggedEvent() async {
        let eventID = UUID()
        let eventStub = StubEventsReader()
        let wristbandStub = StubWristbandsReader()
        eventStub.stubbedRecent = [makeSampleEvent(id: eventID)]
        wristbandStub.stubbedResult = []

        let vm = SearchStartViewModel(
            eventsReader: eventStub,
            wristbandsReader: wristbandStub
        )
        await vm.load()

        let event = vm.events.first!
        #expect(vm.isLogged(event) == false)
    }
}

extension SearchStartViewModelTests {
    @Test("a second load keeps the loaded shows when the reader now fails (#82)")
    func reappearWhileOfflineKeepsContent() async {
        let eventStub = StubEventsReader()
        eventStub.stubbedRecent = [makeSampleEvent()]
        let vm = SearchStartViewModel(eventsReader: eventStub, wristbandsReader: StubWristbandsReader())
        await vm.load()
        eventStub.stubbedRecentError = URLError(.notConnectedToInternet)
        await vm.load()
        #expect(vm.events.count == 1)
        #expect(vm.lastError == nil)
    }
}
