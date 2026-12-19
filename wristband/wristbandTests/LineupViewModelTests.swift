//
//  LineupViewModelTests.swift
//  wristbandTests
//
//  F6-01: LineupViewModel state, scope, edits and remove/Undo (V1-V9).
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("LineupViewModel")
struct LineupViewModelTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()
    private static let now = ISO8601DateFormatter().date(from: "2026-12-01T12:00:00Z")!

    private func makeModel(
        reader: StubProfileReader,
        deleter: StubWristbandDeleter = StubWristbandDeleter()
    ) -> LineupViewModel {
        let source = ProfileViewModel(
            reader: reader, deleter: deleter,
            undoWindow: .seconds(3600), voiceOverUndoWindow: .seconds(7200),
            calendar: Self.utc, refreshFailureMessage: "We couldn't refresh your shows."
        )
        return LineupViewModel(source: source, now: { Self.now }, calendar: Self.utc)
    }

    private func loadedReader() -> StubProfileReader {
        let reader = StubProfileReader()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        return reader
    }

    @Test("V1 initial state is loading with no rows")
    func v1Initial() {
        let model = makeModel(reader: loadedReader())
        #expect(model.state == .loading)
        #expect(model.rows.isEmpty)
        #expect(model.summary == nil)
    }

    @Test("V2 load success ranks rows and sets the summary")
    func v2Load() async {
        let model = makeModel(reader: loadedReader())
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.rows.count == 11)
        #expect(model.rows.first?.item.event.name == "Harbor Lights")
        #expect(model.rows.map(\.rank) == Array(1...11))
        #expect(model.summary == "11 shows ranked · 8.1 average")
    }

    @Test("Venue search preserves score ranks and clearing it keeps the current year")
    func venueSearch() async {
        let model = makeModel(reader: loadedReader())
        await model.load()
        let ranks = model.rows.filter { $0.item.event.venueName == "The Starlite Room" }.map(\.rank)
        model.query = "  STARLite "
        #expect(model.rows.map(\.rank) == ranks)
        #expect(model.rows.count == 2)
        model.scope = .thisYear
        #expect(model.rows.map(\.item.event.name) == ["Low Satellites"])
        #expect(model.summary == "7 shows ranked · 8.0 average")
        model.query = "not a match"
        #expect(model.hasNoMatches)
        #expect(!model.isEmptyForScope)
        model.query = "   "
        #expect(!model.hasNoMatches)
        #expect(model.rows.count == 7)
    }

    @Test("Artist search finds a show billed under a different name")
    func artistSearch() async throws {
        let item = try #require(ProfileFixtures.wristbands().first)
        var event = item.event
        event.artistName = "Northern Lights"
        let reader = StubProfileReader()
        reader.wristbands = .success([
            ProfileWristband(id: item.id, score: item.score, serial: item.serial, event: event)
        ])
        let model = makeModel(reader: reader)
        await model.load()
        model.query = "northern"
        #expect(model.rows.map(\.id) == [item.id])
    }

    @Test("Most recent uses show dates and maintains search after score edits")
    func recentSearch() async throws {
        let model = makeModel(reader: loadedReader())
        await model.load()
        model.sort = .recent
        let dates = model.rows.map(\.item.event.startsAt)
        #expect(dates == dates.sorted(by: >))
        model.query = "rogers"
        #expect(model.rows.map(\.item.event.name) == ["Night Fever", "Glass Coast"])
        let first = try #require(model.rows.first?.item)
        model.applyEdit(first.edited(score: 1, note: "", visibility: first.visibility))
        #expect(model.rows.first?.id == first.id)
        #expect(model.rows.first?.rank == 11)
        model.sort = .ranked
        #expect(model.rows.map(\.item.event.name) == ["Glass Coast", "Night Fever"])
        model.query = "harbor"
        #expect(model.rows.map(\.item.event.name) == ["Harbor Lights"])
    }

    @Test("V3 load failure then retry succeeds")
    func v3Retry() async {
        let reader = StubProfileReader()
        reader.wristbands = .failure(StubProfileReader.StubError())
        let model = makeModel(reader: reader)
        await model.load()
        #expect(model.state == .failed)
        reader.wristbands = .success(ProfileFixtures.wristbands())
        await model.retry()
        #expect(model.state == .loaded)
        #expect(model.rows.count == 11)
    }

    @Test("V4 refresh failure keeps rows and shows the lineup error toast")
    func v4RefreshFailure() async {
        let reader = loadedReader()
        let model = makeModel(reader: reader)
        await model.load()
        reader.wristbands = .failure(StubProfileReader.StubError())
        await model.refresh()
        #expect(model.state == .loaded)
        #expect(model.rows.count == 11)
        #expect(model.source.toast?.message == "We couldn't refresh your shows.")
        #expect(model.source.toast?.variant == .error)
    }

    @Test("V5 empty reader has no wristbands and is not empty-for-scope")
    func v5Empty() async {
        let reader = StubProfileReader()
        reader.wristbands = .success([])
        let model = makeModel(reader: reader)
        await model.load()
        #expect(model.hasNoWristbands)
        #expect(!model.isEmptyForScope)
        #expect(model.summary == nil)
    }

    @Test("V6 festivals scope is empty-for-scope, all time restores")
    func v6Scope() async {
        let model = makeModel(reader: loadedReader())
        await model.load()
        model.scope = .festivals
        #expect(model.rows.isEmpty)
        #expect(model.isEmptyForScope)
        #expect(!model.hasNoWristbands)
        #expect(model.summary == nil)
        model.scope = .thisYear
        #expect(model.rows.count == 7)
        #expect(model.summary == "7 shows ranked · 8.0 average")
        model.scope = .allTime
        #expect(model.rows.count == 11)
        #expect(!model.isEmptyForScope)
    }

    @Test("V7 editing the top score down moves it to last and renumbers")
    func v7Edit() async {
        let model = makeModel(reader: loadedReader())
        await model.load()
        let top = model.rows[0].item
        model.applyEdit(top.edited(score: 1, note: "", visibility: top.visibility))
        #expect(model.rows.last?.item.id == top.id)
        #expect(model.rows.last?.rank == 11)
        #expect(model.rows.first?.item.event.name == "Night Fever")
        #expect(model.rows.map(\.rank) == Array(1...11))
    }

    @Test("V8 remove drops the row with an Undo toast, undo restores its rank")
    func v8RemoveUndo() async {
        let model = makeModel(reader: loadedReader())
        await model.load()
        let target = model.rows[1].item
        model.remove(target.id)
        #expect(model.rows.count == 10)
        #expect(!model.rows.contains { $0.id == target.id })
        #expect(model.rows.map(\.rank) == Array(1...10))
        #expect(model.source.toast?.actionTitle == "Undo")
        model.source.undo()
        model.recompute()
        #expect(model.rows.count == 11)
        #expect(model.rows[1].id == target.id)
        #expect(model.rows[1].rank == 2)
    }

    @Test("V9 ProfileViewModel keeps its default refresh failure message")
    func v9ProfileDefault() async {
        let reader = loadedReader()
        let profile = ProfileViewModel(reader: reader, deleter: StubWristbandDeleter(), calendar: Self.utc)
        await profile.load()
        reader.wristbands = .failure(StubProfileReader.StubError())
        await profile.refresh()
        #expect(profile.toast?.message == "We couldn't refresh your profile.")
    }
}
