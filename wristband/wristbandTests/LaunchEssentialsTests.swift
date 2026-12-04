//
//  LaunchEssentialsTests.swift
//  wristbandTests
//
//  Launch: minimum-age check, search import, data export file, legal links, push token format.
//

import Testing
import Foundation
@testable import wristband

// MARK: - Age gate

@MainActor
@Suite("Age gate")
struct AgeGateTests {

    private func freshDefaults() -> UserDefaults {
        let name = "AgeGateTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private let calendar = Calendar(identifier: .gregorian)
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    @Test("13th birthday passes; the day before doesn't")
    func boundary() {
        let now = date(2026, 11, 21)
        #expect(AgeGateStore.age(birthday: date(2013, 11, 21), now: now, calendar: calendar) == 13)
        #expect(AgeGateStore.age(birthday: date(2013, 11, 22), now: now, calendar: calendar) == 12)

        let passing = AgeGateStore(defaults: freshDefaults())
        #expect(passing.confirm(birthday: date(2013, 11, 21), now: now, calendar: calendar) == .passed)
        let young = AgeGateStore(defaults: freshDefaults())
        #expect(young.confirm(birthday: date(2013, 11, 22), now: now, calendar: calendar) == .tooYoung)
    }

    @Test("only a pass is remembered")
    func onlyPassRemembered() {
        let defaults = freshDefaults()
        let now = date(2026, 11, 21)
        let store = AgeGateStore(defaults: defaults)
        #expect(store.confirm(birthday: date(2020, 1, 1), now: now, calendar: calendar) == .tooYoung)
        #expect(store.status == .unknown)
        #expect(AgeGateStore(defaults: defaults).status == .unknown)
        #expect(store.confirm(birthday: date(1990, 1, 1), now: now, calendar: calendar) == .passed)
        #expect(AgeGateStore(defaults: defaults).status == .passed)
    }

    @Test("a legacy stored too-young value is cleared")
    func legacyCleared() {
        let defaults = freshDefaults()
        defaults.set("tooYoung", forKey: AgeGateStore.defaultsKey)
        #expect(AgeGateStore(defaults: defaults).status == .unknown)
        #expect(defaults.string(forKey: AgeGateStore.defaultsKey) == nil)
    }
}

// MARK: - Search import

final class StubEventImporter: EventImporting, @unchecked Sendable {
    var imported = 3
    var error: (any Error)?
    private(set) var queries: [String] = []
    /// Called before returning, e.g. to add rows to the reader.
    var onImport: () -> Void = {}

    func importEvents(matching query: String) async throws -> Int {
        queries.append(query)
        if let error { throw error }
        onImport()
        return imported
    }
}

nonisolated private func event(_ name: String) -> Event {
    Event(id: UUID(), name: name, venueName: "Venue", venueCity: nil, startsAt: .now, year: 2026,
          source: "ticketmaster", sourceId: name, sourceURL: URL(string: "https://example.com/\(name)"))
}

@MainActor
@Suite("Search import")
struct EventsStoreImportTests {

    @Test("a thin search imports once, then shows the new results")
    func thinSearchImports() async {
        let reader = StubEventsReader()
        reader.stubbedResults = [event("one")]
        let importer = StubEventImporter()
        importer.onImport = { reader.stubbedResults = [event("one"), event("two"), event("three")] }
        let store = EventsStore(reader: reader, debounceDuration: .zero, importer: importer)

        // Typing never imports.
        await store.search(query: "Arkells")
        await store.awaitSearch()
        #expect(importer.queries.isEmpty)
        #expect(store.results.count == 1)

        await store.importIfThin(query: "Arkells")
        #expect(importer.queries == ["Arkells"])
        #expect(store.results.count == 3)
        #expect(reader.searchCallCount == 2)

        // Submitting the same query again (any case): no second import.
        await store.search(query: "arkells")
        await store.importIfThin(query: "arkells")
        #expect(importer.queries.count == 1)
    }

    @Test("full results, short queries and no importer skip the import")
    func skips() async {
        let reader = StubEventsReader()
        reader.stubbedResults = (0..<EventsStore.importThreshold).map { event("e\($0)") }
        let importer = StubEventImporter()
        let store = EventsStore(reader: reader, debounceDuration: .zero, importer: importer)
        await store.search(query: "Arkells")
        await store.importIfThin(query: "Arkells")
        reader.stubbedResults = []
        await store.search(query: "ab")
        await store.importIfThin(query: "ab")
        #expect(importer.queries.isEmpty)

        let plain = EventsStore(reader: reader, debounceDuration: .zero)
        await plain.search(query: "nothing here")
        await plain.importIfThin(query: "nothing here")
        #expect(plain.results.isEmpty)
    }

    @Test("an import failure or nothing new keeps what's on screen without a re-search")
    func failureKeepsResults() async {
        let reader = StubEventsReader()
        reader.stubbedResults = [event("one")]
        let importer = StubEventImporter()
        importer.error = URLError(.notConnectedToInternet)
        let store = EventsStore(reader: reader, debounceDuration: .zero, importer: importer)
        await store.search(query: "Arkells")
        await store.importIfThin(query: "Arkells")
        #expect(store.results.count == 1)
        #expect(store.lastError == nil)
        #expect(reader.searchCallCount == 1)

        importer.error = nil
        importer.imported = 0
        await store.search(query: "Other band")
        await store.importIfThin(query: "Other band")
        #expect(reader.searchCallCount == 2)
    }
}

// MARK: - Data export, legal links, push token

@Suite("Launch helpers")
struct LaunchHelperTests {

    @Test("export file is pretty-printed JSON named by date")
    func exportFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 12))!
        let url = try DataExportFile.write(Data(#"{"b":1,"a":[]}"#.utf8), now: now, directory: directory)
        #expect(url.lastPathComponent == "wristband-data-2026-11-21.json")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("\n"))
        #expect(text.range(of: "\"a\"")!.lowerBound < text.range(of: "\"b\"")!.lowerBound)
    }

    @Test("legal links point at the site and the Welcome line links both")
    func legal() {
        #expect(LegalLinks.terms.absoluteString == "https://wristband-app.github.io/wristband-web/terms.html")
        #expect(LegalLinks.privacy.absoluteString == "https://wristband-app.github.io/wristband-web/privacy.html")
        #expect(LegalLinks.photoCredits.absoluteString == "https://commons.wikimedia.org/")
        #expect(LegalLinks.minimumAge == 13)
        let line = LegalLinks.agreementLine
        #expect(String(line.characters) == WelcomeView.termsLine)
        let links = line.runs.compactMap(\.link)
        #expect(links == [LegalLinks.terms, LegalLinks.privacy])
    }

    @Test("push tokens are lowercase hex, which register_push_token accepts")
    func tokenHex() {
        #expect(PushRegistrar.hex(Data([0x00, 0xAB, 0x10, 0xff])) == "00ab10ff")
    }
}
