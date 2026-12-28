//
//  PeopleSearchStoreTests.swift
//  wristbandTests
//
//  F9-05: PeopleSearchQuery (escaping, sanitising, ranking), PeopleSearchStore and PersonResult.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Stub

/// Records calls. `delays` maps a term to how long its search takes.
final class StubPeopleSearch: PeopleSearching, @unchecked Sendable {
    var searchResult: [PersonResult] = []
    var nearbyResult: [PersonResult] = []
    var city: String?
    var error: Error?
    var delays: [String: Duration] = [:]
    private(set) var searchTerms: [String] = []
    private(set) var nearbyCities: [String] = []

    func search(_ term: String, excluding me: UUID, limit: Int) async throws -> [PersonResult] {
        searchTerms.append(term)
        if let delay = delays[term] { try await Task.sleep(for: delay) }
        if let error { throw error }
        return searchResult
    }
    func nearby(city: String, excluding me: UUID, limit: Int) async throws -> [PersonResult] {
        nearbyCities.append(city)
        return nearbyResult
    }
    func myCity(_ me: UUID) async throws -> String? { city }
}

func makePerson(_ username: String, name: String? = nil, city: String? = nil, id: UUID = UUID()) -> PersonResult {
    PersonResult(id: id, username: username, displayName: name, avatarURL: nil, city: city)
}

// MARK: - Query

@Suite("PeopleSearchQuery")
struct PeopleSearchQueryTests {

    @Test("term trims, drops one leading @ and needs 2 characters")
    func termBasics() {
        #expect(PeopleSearchQuery.term(from: "  @maya ") == "maya")
        #expect(PeopleSearchQuery.term(from: "@@ma") == "@ma")
        #expect(PeopleSearchQuery.term(from: "m") == nil)
        #expect(PeopleSearchQuery.term(from: "@m") == nil)
        #expect(PeopleSearchQuery.term(from: "   ") == nil)
        #expect(PeopleSearchQuery.term(from: "") == nil)
    }

    @Test("term removes PostgREST filter syntax and caps at 40")
    func termSanitises() {
        #expect(PeopleSearchQuery.term(from: "a,b") == "ab")
        #expect(PeopleSearchQuery.term(from: "x)") == nil)
        #expect(PeopleSearchQuery.term(from: "x)y") == "xy")
        #expect(PeopleSearchQuery.term(from: "\"qq\"") == "qq")
        #expect(PeopleSearchQuery.term(from: String(repeating: "a", count: 200))?.count == 40)
    }

    @Test("orFilter escapes backslash, percent and underscore, then quotes the pattern")
    func orFilterEscapes() {
        #expect(PeopleSearchQuery.orFilter("ma") == "username.ilike.\"%ma%\",display_name.ilike.\"%ma%\"")
        // _ becomes \_ (LIKE) and the backslash is doubled for the quoted value.
        #expect(PeopleSearchQuery.orFilter("a_b") == "username.ilike.\"%a\\\\_b%\",display_name.ilike.\"%a\\\\_b%\"")
        #expect(PeopleSearchQuery.orFilter("100%") == "username.ilike.\"%100\\\\%%\",display_name.ilike.\"%100\\\\%%\"")
        #expect(PeopleSearchQuery.orFilter("a\\b") == "username.ilike.\"%a\\\\\\\\b%\",display_name.ilike.\"%a\\\\\\\\b%\"")
    }

    @Test("String.escapedForLike escapes backslash first")
    func likeEscape() {
        #expect("50%_off\\".escapedForLike == "50\\%\\_off\\\\")
        #expect("Edmonton".escapedForLike == "Edmonton")
    }

    @Test("ranked orders exact, prefix, word prefix, contains, then username")
    func ranking() {
        let contains = makePerson("zzmaxx")
        let word = makePerson("bob", name: "Big Max")
        let prefix = makePerson("maxine")
        let exact = makePerson("max")
        let tie = makePerson("maxa")
        let order = PeopleSearchQuery.ranked([contains, word, prefix, tie, exact], term: "max").map(\.username)
        #expect(order == ["max", "maxa", "maxine", "bob", "zzmaxx"])
    }
}

// MARK: - PersonResult

@Suite("PersonResult")
struct PersonResultTests {

    @Test("name falls back to username when display name is nil or blank")
    func nameFallback() {
        #expect(makePerson("sam").name == "sam")
        #expect(makePerson("sam", name: "   ").name == "sam")
        #expect(makePerson("mayar", name: "Maya Rao").name == "Maya Rao")
    }

    @Test("initials and subtitle")
    func initialsAndSubtitle() {
        #expect(makePerson("mayar", name: "Maya Rao").initials == "MR")
        #expect(makePerson("sam").subtitle == "@sam")
        #expect(makePerson("sam", city: "Edmonton").subtitle == "@sam · Edmonton")
        #expect(makePerson("sam", city: " ").subtitle == "@sam")
    }
}

// MARK: - Store

@MainActor
@Suite("PeopleSearchStore")
struct PeopleSearchStoreTests {

    private let me = UUID()

    private func makeStore(_ stub: StubPeopleSearch, signedIn: Bool = true) -> PeopleSearchStore {
        let me = me
        return PeopleSearchStore(searcher: stub, debounce: .zero, currentUserID: { signedIn ? me : nil })
    }

    @Test("empty or one-character query makes no call and goes idle")
    func shortQuery() async {
        let stub = StubPeopleSearch()
        let store = makeStore(stub)
        await store.search("")
        await store.search("m")
        await store.search("@m")
        #expect(stub.searchTerms.isEmpty)
        #expect(store.phase == .idle)
        #expect(store.results.isEmpty)
    }

    @Test("a short query clears earlier results")
    func shortQueryClears() async {
        let stub = StubPeopleSearch()
        stub.searchResult = [makePerson("maya")]
        let store = makeStore(stub)
        await store.search("ma")
        #expect(store.results.count == 1)
        await store.search("m")
        #expect(store.results.isEmpty)
        #expect(store.isEmptyResult == false)
    }

    @Test("results exclude the current user even when the searcher returns them")
    func excludesSelf() async {
        let stub = StubPeopleSearch()
        stub.searchResult = [makePerson("me", id: me), makePerson("maya")]
        let store = makeStore(stub)
        await store.search("ma")
        #expect(store.results.map(\.username) == ["maya"])
        #expect(store.phase == .loaded)
    }

    @Test("zero rows after loading is an empty result")
    func emptyResult() async {
        let store = makeStore(StubPeopleSearch())
        await store.search("zz")
        #expect(store.isEmptyResult)
    }

    @Test("failure sets failed and the error message")
    func failure() async {
        let stub = StubPeopleSearch()
        stub.error = PeopleSearchError.notConfigured
        let store = makeStore(stub)
        await store.search("ma")
        #expect(store.phase == .failed)
        #expect(store.errorMessage == "Couldn't load people. Check your connection.")
    }

    @Test("a slow older query never overwrites a newer one")
    func staleGuard() async {
        let stub = StubPeopleSearch()
        stub.delays["slow"] = .milliseconds(200)
        stub.searchResult = [makePerson("old")]
        let store = makeStore(stub)
        let first = Task { await store.search("slow") }
        while stub.searchTerms.isEmpty { await Task.yield() }
        stub.searchResult = [makePerson("new")]
        await store.search("fast")
        await first.value
        #expect(store.results.map(\.username) == ["new"])
        #expect(store.lastTerm == "fast")
    }

    @Test("uncancelled keystrokes inside the debounce make only the latest call")
    func debounceWithoutCancel() async {
        let stub = StubPeopleSearch()
        let me = me
        let store = PeopleSearchStore(searcher: stub, debounce: .milliseconds(100), currentUserID: { me })
        let a = Task { await store.search("ma") }
        let b = Task { await store.search("mad") }
        let c = Task { await store.search("madi") }
        _ = await (a.value, b.value, c.value)
        #expect(stub.searchTerms == ["madi"])
    }

    @Test("the search term is sanitised before it reaches the searcher")
    func sanitisedTerm() async {
        let stub = StubPeopleSearch()
        let store = makeStore(stub)
        await store.search("@ma,ya")
        #expect(stub.searchTerms == ["maya"])
    }

    @Test("no signed-in user means no calls")
    func noUser() async {
        let stub = StubPeopleSearch()
        stub.city = "Edmonton"
        let store = makeStore(stub, signedIn: false)
        await store.search("maya")
        await store.loadSuggestions()
        #expect(stub.searchTerms.isEmpty)
        #expect(stub.nearbyCities.isEmpty)
    }

    @Test("suggestions load for the saved city and exclude the caller")
    func suggestions() async {
        let stub = StubPeopleSearch()
        stub.city = "Edmonton"
        stub.nearbyResult = [makePerson("me", id: me), makePerson("dev")]
        let store = makeStore(stub)
        await store.loadSuggestions()
        #expect(stub.nearbyCities == ["Edmonton"])
        #expect(store.suggestions.map(\.username) == ["dev"])
        #expect(store.suggestionsCity == "Edmonton")
    }

    @Test("no city means no nearby call")
    func suggestionsWithoutCity() async {
        let stub = StubPeopleSearch()
        let store = makeStore(stub)
        await store.loadSuggestions()
        #expect(stub.nearbyCities.isEmpty)
        #expect(store.suggestions.isEmpty)
        #expect(store.suggestionsCity == nil)
    }
}
