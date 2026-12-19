//
//  ArtistsStepViewModelTests.swift
//  wristbandTests
//
//  F9-03b: picks, search, diff save and missing-table behaviour with a fake store.
//

import Testing
import Foundation
@testable import wristband

private final class FakeStore: FavouriteArtistsStoring, @unchecked Sendable {
    struct Save: Equatable { let add: [String]; let remove: [String] }
    var stored: [String] = []
    var searchable: [String] = []
    var saveError: (any Error)?
    var duringLoad: (@MainActor () async -> Void)?
    var loadError: (any Error)?
    var searchError: (any Error)?
    private(set) var saves: [Save] = []
    private(set) var searchedQueries: [String] = []
    private(set) var loadCalls = 0

    func configure(stored: [String] = [], searchable: [String] = [], saveError: (any Error)? = nil,
                   loadError: (any Error)? = nil, searchError: (any Error)? = nil) {
        self.stored = stored; self.searchable = searchable; self.saveError = saveError
        self.loadError = loadError; self.searchError = searchError
    }

    func load(userID: UUID) async throws -> [String] {
        await duringLoad?()
        loadCalls += 1
        if let loadError { throw loadError }
        return stored
    }
    func save(userID: UUID, add: [String], remove: [String]) async throws {
        if let saveError { throw saveError }
        saves.append(Save(add: add, remove: remove))
    }
    func searchNames(_ query: String, limit: Int) async throws -> [String] {
        searchedQueries.append(query)
        if let searchError { throw searchError }
        return searchable
    }
}

private struct Boom: Error {}

@MainActor
@Suite("ArtistsStepViewModel")
struct ArtistsStepViewModelTests {

    private func makeViewModel(_ store: FakeStore, userID: UUID? = UUID()) -> ArtistsStepViewModel {
        ArtistsStepViewModel(store: store, userID: userID, debounce: .zero)
    }

    @Test("CTA title and canContinue for 0 to 4 picks")
    func cta() {
        let viewModel = makeViewModel(FakeStore())
        let expected = ["Pick 3 more", "Pick 2 more", "Pick 1 more", "Continue with 3", "Continue with 4"]
        for (count, title) in expected.enumerated() {
            #expect(viewModel.ctaTitle == title)
            #expect(viewModel.canContinue == (count >= 3))
            viewModel.toggle("Artist \(count)")
        }
    }

    @Test("toggle is idempotent and case-insensitive")
    func toggle() {
        let viewModel = makeViewModel(FakeStore())
        viewModel.toggle("Night Fever")
        #expect(viewModel.isSelected("night fever"))
        viewModel.toggle("NIGHT FEVER")
        #expect(viewModel.selected.isEmpty)
    }

    @Test("load preselects and prepends non-catalog names")
    func preselect() async {
        let store = FakeStore()
        store.configure(stored: ["Crimson Echo", "Glass Coast"])
        let viewModel = makeViewModel(store)
        await viewModel.load()
        #expect(viewModel.selected == ["Crimson Echo", "Glass Coast"])
        #expect(viewModel.gridNames.first == "Crimson Echo")
        #expect(viewModel.gridNames.count == ArtistCatalog.featured.count + 1)
        #expect(viewModel.isSelected("Glass Coast"))
    }

    @Test("save writes only the diff")
    func diffSave() async {
        let store = FakeStore()
        store.configure(stored: ["Crimson Echo", "Glass Coast", "Afterglow"])
        let viewModel = makeViewModel(store)
        await viewModel.load()
        viewModel.toggle("Crimson Echo")
        viewModel.toggle("Night Fever")
        #expect(await viewModel.save())
        #expect(await store.saves == [.init(add: ["Night Fever"], remove: ["Crimson Echo"])])
    }

    @Test("save with no changes writes nothing")
    func unchanged() async {
        let store = FakeStore()
        store.configure(stored: ["Glass Coast"])
        let viewModel = makeViewModel(store)
        await viewModel.load()
        #expect(await viewModel.save())
        #expect(await store.saves.isEmpty)
    }

    @Test("nil user advances without touching the store")
    func nilUser() async {
        let store = FakeStore()
        let viewModel = makeViewModel(store, userID: nil)
        await viewModel.load()
        viewModel.toggle("Night Fever")
        #expect(await viewModel.save())
        #expect(await store.loadCalls == 0)
        #expect(await store.saves.isEmpty)
    }

    @Test("missing hosted table: load starts empty, save advances without an error")
    func missingTable() async {
        let store = FakeStore()
        store.configure(saveError: FavouriteArtistsStoreError.unavailable,
                              loadError: FavouriteArtistsStoreError.unavailable)
        let viewModel = makeViewModel(store)
        await viewModel.load()
        #expect(viewModel.selected.isEmpty)
        viewModel.toggle("Night Fever")
        #expect(await viewModel.save())
        #expect(viewModel.saveError == nil)
    }

    @Test("other save errors set the message, return false and keep loaded")
    func saveFailure() async {
        let store = FakeStore()
        store.configure(stored: ["Glass Coast"], saveError: Boom())
        let viewModel = makeViewModel(store)
        await viewModel.load()
        viewModel.toggle("Night Fever")
        #expect(await viewModel.save() == false)
        #expect(viewModel.saveError == ArtistsStepViewModel.saveErrorMessage)
        #expect(viewModel.loaded == ["Glass Coast"])
        #expect(viewModel.phase == .idle)
        store.configure(stored: ["Glass Coast"])
        #expect(await viewModel.save())
        #expect(viewModel.saveError == nil)
        #expect(viewModel.loaded == ["Glass Coast", "Night Fever"])
    }

    @Test("skip path: toggling without calling save writes and deletes nothing")
    func skipWritesNothing() async {
        let store = FakeStore()
        store.configure(stored: ["Glass Coast"])
        let viewModel = makeViewModel(store)
        await viewModel.load()
        viewModel.toggle("Glass Coast")
        viewModel.toggle("Night Fever")
        #expect(await store.saves.isEmpty)
    }

    @Test("search under 2 characters never queries and shows the catalog")
    func shortQuery() async {
        let store = FakeStore()
        let viewModel = makeViewModel(store)
        viewModel.query = "c"
        await viewModel.queryChanged()
        #expect(await store.searchedQueries.isEmpty)
        #expect(!viewModel.isSearchActive)
        #expect(viewModel.gridNames == ArtistCatalog.featured)
    }

    @Test("search merges catalog and event matches, deduped, with stripped characters")
    func search() async {
        let store = FakeStore()
        store.configure(searchable: ["Afterglow", "afterglow", "After Dark"])
        let viewModel = makeViewModel(store)
        viewModel.query = " af%ter "
        await viewModel.queryChanged()
        #expect(await store.searchedQueries == ["after"])
        #expect(viewModel.gridNames == ["Afterglow", "After Dark"])
        #expect(viewModel.phase == .idle)
        #expect(!viewModel.showsNoResults)
    }

    @Test("a query typed while the first load is running is searched once the load finishes")
    func queryDuringLoad() async {
        let store = FakeStore()
        store.configure(searchable: ["Afterglow"])
        let viewModel = makeViewModel(store)
        store.duringLoad = { [unowned viewModel, unowned store] in
            #expect(viewModel.phase == .loading)
            viewModel.query = "after"
            await viewModel.queryChanged()
            #expect(store.searchedQueries.isEmpty)
        }
        await viewModel.load()
        #expect(store.searchedQueries == ["after"])
        #expect(viewModel.gridNames.contains("Afterglow"))
        #expect(viewModel.phase == .idle)
    }

    @Test("search failure keeps catalog matches and sets searchFailed")
    func searchFailure() async {
        let store = FakeStore()
        store.configure(searchError: Boom())
        let viewModel = makeViewModel(store)
        viewModel.query = "glass"
        await viewModel.queryChanged()
        #expect(viewModel.searchFailed)
        #expect(viewModel.gridNames == ["Glass Coast"])
        #expect(viewModel.phase == .idle)
    }

    @Test("no matches shows the empty state; picks survive clearing the query")
    func noResultsAndClear() async {
        let viewModel = makeViewModel(FakeStore())
        viewModel.toggle("Crimson Echo")
        viewModel.query = "zzzz"
        await viewModel.queryChanged()
        #expect(viewModel.showsNoResults)
        viewModel.query = ""
        await viewModel.queryChanged()
        #expect(viewModel.gridNames.first == "Crimson Echo")
        #expect(viewModel.selected == ["Crimson Echo"])
    }
}

@Suite("SupabaseFavouriteArtistsStore suggestions")
struct ArtistSuggestionTests {
    private func row(_ artist: String?, _ name: String) throws -> SupabaseFavouriteArtistsStore.EventArtistRow {
        let json = #"{"artist_name": \#(artist.map { "\"\($0)\"" } ?? "null"), "name": "\#(name)"}"#
        return try JSONDecoder().decode(SupabaseFavouriteArtistsStore.EventArtistRow.self, from: Data(json.utf8))
    }

    @Test("artist_name wins, name is the fallback, duplicates dropped in order")
    func fallbackAndDistinct() throws {
        let rows = [try row("Crimson Echo", "Crimson Circuit"), try row(nil, "Lantern Parade"),
                    try row("Crimson Echo", "Crimson North"), try row("The Drift", "The Drift")]
        #expect(SupabaseFavouriteArtistsStore.distinctSuggestions(rows)
                == ["Crimson Echo", "Lantern Parade", "The Drift"])
    }
}
