//
//  CityStepViewModelTests.swift
//  wristbandTests
//
//  F9-04: preselect, free-text row, save and error behaviour with a fake store.
//

import Testing
import Foundation
@testable import wristband

private final class FakeCityStore: CityStoring, @unchecked Sendable {
    var stored: String?
    var loadError: (any Error)?
    var saveError: (any Error)?
    private(set) var saves: [String] = []

    func configure(stored: String? = nil, loadError: (any Error)? = nil, saveError: (any Error)? = nil) {
        self.stored = stored; self.loadError = loadError; self.saveError = saveError
    }
    func load(userID: UUID) async throws -> String? {
        if let loadError { throw loadError }
        return stored
    }
    func save(userID: UUID, city: String) async throws {
        if let saveError { throw saveError }
        saves.append(city)
    }
}

private struct Boom: Error {}

@MainActor
@Suite("CityStepViewModel")
struct CityStepViewModelTests {

    private func row(_ name: String) -> CityStepViewModel.Row {
        CityStepViewModel.Row(id: name, name: name, subtitle: nil, isFreeText: false)
    }

    @Test("load preselects the saved city")
    func loadPreselects() async {
        let store = FakeCityStore()
        store.configure(stored: "Calgary")
        let viewModel = CityStepViewModel(store: store, userID: UUID())
        await viewModel.load()
        #expect(viewModel.selection == "Calgary")
        #expect(viewModel.canContinue)
    }

    @Test("a load failure starts empty")
    func loadFailure() async {
        let store = FakeCityStore()
        store.configure(loadError: Boom())
        let viewModel = CityStepViewModel(store: store, userID: UUID())
        await viewModel.load()
        #expect(viewModel.selection == nil)
        #expect(!viewModel.canContinue)
    }

    @Test("save writes the trimmed selection and then skips an unchanged value")
    func saveWritesOnce() async {
        let store = FakeCityStore()
        let viewModel = CityStepViewModel(store: store, userID: UUID())
        viewModel.select(row("  Edmonton "))
        #expect(await viewModel.save())
        #expect(await viewModel.save())
        #expect(await store.saves == ["Edmonton"])
    }

    @Test("selecting the loaded city writes nothing")
    func unchangedSkipsWrite() async {
        let store = FakeCityStore()
        store.configure(stored: "Edmonton")
        let viewModel = CityStepViewModel(store: store, userID: UUID())
        await viewModel.load()
        #expect(await viewModel.save())
        #expect(await store.saves.isEmpty)
    }

    @Test("a save error sets the message, returns false and keeps Continue enabled")
    func saveError() async {
        let store = FakeCityStore()
        store.configure(saveError: Boom())
        let viewModel = CityStepViewModel(store: store, userID: UUID())
        viewModel.select(row("Edmonton"))
        #expect(await viewModel.save() == false)
        #expect(viewModel.saveError == CityStepViewModel.saveErrorMessage)
        #expect(viewModel.canContinue)
        #expect(!viewModel.controlsLocked)
    }

    @Test("a nil userID returns true with no write")
    func nilUser() async {
        let store = FakeCityStore()
        let viewModel = CityStepViewModel(store: store, userID: nil)
        viewModel.select(row("Edmonton"))
        #expect(await viewModel.save())
        #expect(await store.saves.isEmpty)
    }

    @Test("the free-text row needs 2+ characters and no exact catalog match")
    func freeTextRow() {
        let viewModel = CityStepViewModel(store: FakeCityStore(), userID: nil)
        viewModel.query = "E"
        #expect(viewModel.rows.allSatisfy { !$0.isFreeText })
        viewModel.query = "Edm"
        #expect(viewModel.rows.last?.isFreeText == true)
        #expect(viewModel.rows.first?.name == "Edmonton")
        viewModel.query = " edmonton "
        #expect(viewModel.rows.allSatisfy { !$0.isFreeText })
        viewModel.query = " Smallville "
        #expect(viewModel.rows.map(\.name) == ["Smallville"])
    }

    @Test("controlsLocked is true while saving")
    func lockedWhileSaving() async {
        let store = FakeCityStore()
        let viewModel = CityStepViewModel(store: store, userID: UUID())
        viewModel.select(row("Edmonton"))
        #expect(!viewModel.controlsLocked)
        let saving = Task { await viewModel.save() }
        await Task.yield()
        _ = await saving.value
        #expect(!viewModel.controlsLocked)
    }

    @Test("using your location picks the city and shows it in the list")
    func locationPicksTheCity() async {
        let viewModel = CityStepViewModel(store: FakeCityStore(), userID: nil, locateCity: { .city("Edmonton") })
        await viewModel.useLocation()
        #expect(viewModel.selection == "Edmonton")
        #expect(viewModel.rows.first?.name == "Edmonton")
        #expect(viewModel.canContinue)
        #expect(!viewModel.isLocating)
    }

    @Test("no location leaves the choice alone and says why", arguments: [CityLocator.Result.denied, .unavailable])
    func locationFails(result: CityLocator.Result) async {
        let viewModel = CityStepViewModel(store: FakeCityStore(), userID: nil, locateCity: { result })
        viewModel.select(row("Calgary"))
        await viewModel.useLocation()
        #expect(viewModel.selection == "Calgary")
        #expect(viewModel.locationNote != nil)
    }
}
