//
//  SearchResultsViewModelTests.swift
//  wristbandTests
//
//  Unit tests for SearchResultsViewModel (F2-03).
//  Uses StubEventsReader (from EventsStoreTests.swift, same module) and a
//  local StubWristbandsReader. No network calls; no Supabase SDK import.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stub

/// In-memory WristbandsReader for SearchResultsViewModel tests.
private final class StubWristbandsReader: WristbandsReader, @unchecked Sendable {
    var stubbedResult: Set<UUID> = []
    var stubbedError: Error?
    private(set) var callCount = 0

    func loggedEventIDs(in eventIDs: [UUID]) async throws -> Set<UUID> {
        callCount += 1
        if let error = stubbedError { throw error }
        return stubbedResult
    }
}

// MARK: - Helpers

private func makeSampleEvent(
    id: UUID = UUID(),
    name: String = "Test Event",
    venueName: String = "Test Venue"
) -> Event {
    Event(
        id: id, name: name, venueName: venueName, venueCity: nil,
        startsAt: Date(timeIntervalSince1970: 1_743_811_200),
        year: 2026, source: "test", sourceId: "test-1"
    )
}

@MainActor
private func makeVM(
    events: [Event] = [],
    loggedIDs: Set<UUID> = [],
    wristbandsError: Error? = nil,
    defaults: UserDefaults? = nil,
    people: [PersonResult] = []
) -> (SearchResultsViewModel, StubEventsReader, StubWristbandsReader) {
    let stub = StubEventsReader()
    stub.stubbedResults = events
    let peopleStub = StubPeopleSearch()
    peopleStub.searchResult = people
    let wbReader = StubWristbandsReader()
    wbReader.stubbedResult = loggedIDs
    wbReader.stubbedError = wristbandsError

    let store = EventsStore(reader: stub, debounceDuration: .zero)
    let recents = RecentSearchesStore(
        defaults: defaults ?? {
            let d = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
            d.removeObject(forKey: "wb.recentSearches.v1")
            return d
        }()
    )
    let vm = SearchResultsViewModel(
        eventsStore: store,
        recentSearches: recents,
        wristbandsReader: wbReader,
        people: PeopleSearchStore(searcher: peopleStub, debounce: .zero, currentUserID: { UUID() })
    )
    return (vm, stub, wbReader)
}

// MARK: - Suite

@MainActor
@Suite("SearchResultsViewModel")
struct SearchResultsViewModelTests {

    // MARK: - hasQuery

    @Test("hasQuery is false for empty query")
    func hasQueryFalseForEmptyQuery() async {
        let (vm, _, _) = makeVM()
        vm.query = ""
        #expect(vm.hasQuery == false)
    }

    @Test("hasQuery is false for whitespace-only query")
    func hasQueryFalseForWhitespace() async {
        let (vm, _, _) = makeVM()
        vm.query = "   "
        #expect(vm.hasQuery == false)
    }

    @Test("hasQuery is true for non-empty query")
    func hasQueryTrueForNonEmpty() async {
        let (vm, _, _) = makeVM()
        vm.query = "night"
        #expect(vm.hasQuery == true)
    }

    // MARK: - onQueryChange

    @Test("onQueryChange triggers EventsStore search")
    func onQueryChangeTriggersEventsStoreSearch() async {
        let (vm, stub, _) = makeVM(events: [makeSampleEvent(name: "Night Fever")])

        vm.query = "night"
        await vm.onQueryChange("night")
        await vm.eventsStore.awaitSearch()

        #expect(stub.receivedQueries.last == "night")
        #expect(vm.eventsStore.results.count == 1)
    }

    @Test("onQueryChange loads loggedEventIDs after results arrive")
    func onQueryChangeLoadsLoggedEventIDsAfterResults() async {
        let eventID = UUID()
        let (vm, _, wbReader) = makeVM(
            events: [makeSampleEvent(id: eventID)],
            loggedIDs: [eventID]
        )

        vm.query = "night"
        await vm.onQueryChange("night")
        await vm.eventsStore.awaitSearch()

        #expect(wbReader.callCount == 1)
        #expect(vm.loggedEventIDs.contains(eventID))
    }

    @Test("wristbandsReader error keeps prior loggedEventIDs intact")
    func wristbandsReaderErrorKeepsPriorLoggedEventIDs() async {
        struct TestError: Error {}
        let eventID = UUID()
        let (vm, _, wbReader) = makeVM(
            events: [makeSampleEvent(id: eventID)],
            loggedIDs: [eventID]
        )

        // First query populates loggedEventIDs.
        vm.query = "night"
        await vm.onQueryChange("night")
        await vm.eventsStore.awaitSearch()
        #expect(vm.loggedEventIDs.contains(eventID), "Pre-condition: IDs populated")

        // Now throw on the second wristbands lookup.
        wbReader.stubbedError = TestError()
        wbReader.stubbedResult = []
        vm.query = "day"
        await vm.onQueryChange("day")
        await vm.eventsStore.awaitSearch()

        // loggedEventIDs unchanged — false-negative fallback.
        #expect(vm.loggedEventIDs.contains(eventID), "Prior IDs must be retained after error")
        // But results update with the new search.
        #expect(vm.eventsStore.results.count == 1)
    }

    // MARK: - onSubmit

    @Test("onSubmit adds trimmed query to recentSearches")
    func onSubmitAddsTrimmedQueryToRecents() async {
        let (vm, _, _) = makeVM()
        vm.query = "  velvet  "
        await vm.onSubmit()

        #expect(vm.recentSearches.recent.first == "velvet")
    }

    @Test("onSubmit on empty/whitespace query is a no-op")
    func onSubmitOnEmptyQueryIsNoOp() async {
        let (vm, _, _) = makeVM()
        vm.query = "   "
        await vm.onSubmit()

        #expect(vm.recentSearches.recent.isEmpty)
    }

    // MARK: - selectRecent

    @Test("selectRecent seeds query, adds to recents, and triggers search")
    func selectRecentSeedsFieldAndAddsAndSearches() async {
        let (vm, stub, _) = makeVM(events: [makeSampleEvent(name: "Night Fever")])

        await vm.selectRecent("Night Fever")
        await vm.eventsStore.awaitSearch()

        #expect(vm.query == "Night Fever")
        #expect(vm.recentSearches.recent.first == "Night Fever")
        #expect(stub.receivedQueries.last == "Night Fever")
    }

    // MARK: - people

    @Test("onQueryChange drives the people store")
    func queryChangeSearchesPeople() async {
        let (vm, _, _) = makeVM(people: [makePerson("maya")])
        await vm.onQueryChange("ma")
        #expect(vm.people.results.map(\.username) == ["maya"])
    }

    @Test("openPerson pushes the friend, records the query and ignores a second push")
    func openPersonPushesOnce() async {
        let (vm, _, _) = makeVM()
        vm.query = "maya"
        let maya = makePerson("maya", name: "Maya Rao")
        vm.openPerson(maya)
        #expect(vm.pushedFriend?.id == maya.id)
        #expect(vm.recentSearches.recent.first == "maya")
        vm.openPerson(makePerson("dev"))
        #expect(vm.pushedFriend?.id == maya.id)
    }

    // MARK: - onResultOpened

    @Test("onResultOpened adds current query to recentSearches")
    func onResultOpenedAddsQueryToRecents() async {
        let (vm, _, _) = makeVM(events: [makeSampleEvent()])
        vm.query = "folk fest"

        vm.onResultOpened(makeSampleEvent())

        #expect(vm.recentSearches.recent.first == "folk fest")
    }

    @Test("Log pill pushes the event with logOnOpen; a plain open clears it")
    func logPillSetsLogOnOpen() async {
        let (vm, _, _) = makeVM(events: [makeSampleEvent()])
        let event = makeSampleEvent()

        vm.onResultOpened(event, log: true)
        #expect(vm.pushedEvent?.id == event.id)
        #expect(vm.logOnOpen)

        vm.pushedEvent = nil
        vm.openEvent(event)
        #expect(!vm.logOnOpen)
    }

    @Test("A second open while an event is pushed is ignored")
    func secondOpenWhilePushedIsIgnored() {
        let (vm, _, _) = makeVM(events: [])
        let first = makeSampleEvent()
        vm.openEvent(first, log: true)
        vm.openEvent(makeSampleEvent(), log: false)
        #expect(vm.pushedEvent?.id == first.id)
        #expect(vm.logOnOpen)
    }

    // MARK: - filteredEmptyState (AC §9)

    @Test("filteredEmptyState returns false while loading, regardless of tab")
    func filteredEmptyStateFalseWhileLoading() async {
        // HangingEventsReader keeps the store in isLoading == true indefinitely
        // so we can check the predicate before the search resolves.
        struct HangingReader: EventsReader {
            func search(query: String, limit: Int) async throws -> [Event] {
                try await Task.sleep(for: .seconds(60)); return []
            }
            func recent(limit: Int, within: Duration, now: Date) async throws -> [Event] { [] }
        }

        let store = EventsStore(reader: HangingReader(), debounceDuration: .zero)
        let vm = SearchResultsViewModel(eventsStore: store, wristbandsReader: StubWristbandsReader())
        vm.query = "night"

        // search() sets isLoading = true synchronously, then spawns an internal Task
        // that blocks in the hanging reader. Calling await here returns after the
        // synchronous portion completes; isLoading is now true.
        await store.search(query: "night")

        #expect(store.isLoading == true, "Pre-condition: store is loading")
        for tab in SearchResultTab.allCases {
            #expect(vm.filteredEmptyState(for: tab) == false,
                    "filteredEmptyState must be false while loading (tab: \(tab))")
        }
        // Allow the store deinit to cancel the in-flight task cleanly.
    }

    @Test("filteredEmptyState returns false when lastError is set")
    func filteredEmptyStateFalseWithError() async {
        struct E: Error {}
        let (vm, stub, _) = makeVM(events: [])
        stub.stubbedError = E()
        vm.query = "night"
        await vm.onQueryChange("night")
        await vm.eventsStore.awaitSearch()

        // lastError is now set; empty-state predicate must stay false.
        #expect(vm.eventsStore.lastError != nil, "Pre-condition: lastError set")
        for tab in SearchResultTab.allCases {
            #expect(vm.filteredEmptyState(for: tab) == false,
                    "filteredEmptyState must be false when lastError is set (tab: \(tab))")
        }
    }

    @Test("filteredEmptyState shows-tab returns true when results are empty")
    func filteredEmptyStateShowsTabTrueWhenEmpty() async {
        let (vm, _, _) = makeVM(events: [])
        vm.query = "velvet hors"
        await vm.onQueryChange("velvet hors")
        await vm.eventsStore.awaitSearch()

        #expect(vm.filteredEmptyState(for: .shows) == true)
        // All-tab is also empty (no people either)
        #expect(vm.filteredEmptyState(for: .all) == true)
    }

    @Test("filteredEmptyState shows-tab returns false when results are present")
    func filteredEmptyStateShowsTabFalseWhenResultsPresent() async {
        let (vm, _, _) = makeVM(events: [makeSampleEvent(name: "Night Fever")])
        vm.query = "night"
        await vm.onQueryChange("night")
        await vm.eventsStore.awaitSearch()

        #expect(vm.filteredEmptyState(for: .shows) == false)
    }

    @Test("filteredEmptyState tours and festivals tabs never return true")
    func filteredEmptyStateToursFestivalsNeverTrue() async {
        // Even with an empty query result set, tours/festivals always show their stub row.
        let (vm, _, _) = makeVM(events: [])
        vm.query = "velvet hors"
        await vm.onQueryChange("velvet hors")
        await vm.eventsStore.awaitSearch()

        #expect(vm.filteredEmptyState(for: .tours) == false,
                "tours always has the stub row — empty state must never fire")
        #expect(vm.filteredEmptyState(for: .festivals) == false,
                "festivals always has the stub row — empty state must never fire")
    }

    @Test("filteredEmptyState people-tab returns true once loaded with no people")
    func filteredEmptyStatePeopleTabTrueForNonMatch() async {
        let (vm, _, _) = makeVM(events: [])
        vm.query = "foo"
        await vm.onQueryChange("foo")
        await vm.eventsStore.awaitSearch()

        #expect(vm.filteredEmptyState(for: .people) == true)
    }

    @Test("filteredEmptyState people-tab returns false when people are found")
    func filteredEmptyStatePeopleTabFalseForMatch() async {
        let (vm, _, _) = makeVM(events: [], people: [makePerson("nina")])
        vm.query = "nina"
        await vm.onQueryChange("nina")
        await vm.eventsStore.awaitSearch()

        #expect(vm.filteredEmptyState(for: .people) == false)
    }
}
