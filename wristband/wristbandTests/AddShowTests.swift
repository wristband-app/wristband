//
//  AddShowTests.swift
//  wristbandTests
//
//  Adding a show we don't have: what gets sent, what each failure says, and where it leads.
//

import Foundation
import Testing
@testable import wristband

private final class StubShowAdder: ShowAdder, @unchecked Sendable {
    var error: Error?
    private(set) var added: [NewShow] = []

    func add(_ show: NewShow) async throws -> Event {
        added.append(show)
        if let error { throw error }
        return .placeholder(name: show.name, venueName: show.venue)
    }
}

@MainActor
@Suite("Add your show")
struct AddShowTests {

    private func makeModel(_ adder: StubShowAdder, timeZone: TimeZone = .gmt) -> AddShowViewModel {
        let model = AddShowViewModel(name: "  Rod Stewart ", adder: adder, timeZone: timeZone)
        model.venue = "Northlands Coliseum"
        model.city = " Edmonton"
        return model
    }

    private func makeSearch(events: [Event] = []) -> SearchResultsViewModel {
        let reader = StubEventsReader()
        reader.stubbedResults = events
        return SearchResultsViewModel(
            eventsStore: EventsStore(reader: reader, debounceDuration: .zero),
            recentSearches: RecentSearchesStore(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        )
    }

    @Test("sends trimmed text and the day where the phone is, not the UTC day")
    func sendsLocalDay() async throws {
        let adder = StubShowAdder()
        let model = makeModel(adder, timeZone: try #require(TimeZone(identifier: "America/Edmonton")))
        model.date = Date(timeIntervalSince1970: 711_867_600) // 1992-07-23 05:00 UTC, still the 22nd in Edmonton

        let event = await model.add()

        #expect(event?.name == "Rod Stewart")
        #expect(adder.added == [NewShow(name: "Rod Stewart", venue: "Northlands Coliseum", city: "Edmonton", day: "1992-07-22")])
        #expect(!model.isSaving)
    }

    @Test("needs an artist, a venue and a city")
    func needsEveryField() async {
        let adder = StubShowAdder()
        let model = makeModel(adder)
        #expect(model.canAdd)
        model.venue = "   "
        #expect(!model.canAdd)
        #expect(await model.add() == nil)
        #expect(adder.added.isEmpty)
    }

    @Test("each failure says what to do next and keeps what was typed", arguments: [
        (ShowAdderError.objectionable, "Some of those words aren't allowed. Change them and try again."),
        (.dailyLimit, "You've added a lot of shows today. Try again tomorrow."),
        (.notConfigured, "We couldn't add your show. Please try again."),
    ])
    func failureMessages(error: ShowAdderError, message: String) async {
        let adder = StubShowAdder()
        adder.error = error
        let model = makeModel(adder)

        #expect(await model.add() == nil)
        #expect(model.errorMessage == message)
        #expect(model.venue == "Northlands Coliseum")
        #expect(model.canAdd)
    }

    @Test("an added show opens with its Log sheet up, once")
    func addedShowOpensLog() {
        let search = makeSearch()
        search.startAddingShow()
        #expect(search.isAddingShow)
        let event = Event.placeholder(name: "Rod Stewart")
        search.addedShow = event

        search.finishAddingShow()

        #expect(search.pushedEvent == event)
        #expect(search.logOnOpen)
        #expect(search.addedShow == nil)
    }

    @Test("closing the sheet without adding opens nothing")
    func cancelOpensNothing() {
        let search = makeSearch()
        search.startAddingShow()
        search.finishAddingShow()
        #expect(search.pushedEvent == nil)
    }

    @Test("the card sits under an artist's other nights, and leaves the empty state to itself")
    func cardUnderResults() async {
        let found = makeSearch(events: [.placeholder(name: "Rod Stewart")])
        found.query = "rod stewart"
        await found.onQueryChange("rod stewart")
        #expect(found.showsAddCard)
        found.selectedTab = .people
        #expect(!found.showsAddCard)

        let nothing = makeSearch()
        await nothing.onQueryChange("rod stewart")
        #expect(!nothing.showsAddCard)
    }

    @Test("without a client the live adder throws notConfigured")
    func liveAdderNeedsClient() async {
        await #expect(throws: ShowAdderError.notConfigured) {
            try await SupabaseShowAdder(client: nil).add(NewShow(name: "a", venue: "b", city: "c", day: "2026-01-01"))
        }
    }
}
