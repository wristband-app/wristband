//
//  ChecklistViewModelTests.swift
//  wristbandTests
//
//  Getting started steps: what ticks them, when the last one opens, and when the list ends.
//

import Testing
import Foundation
@testable import wristband

private final class StubReader: ReadyEventsReader, @unchecked Sendable {
    struct Failure: Error {}
    var events: [Event] = []
    var plans = false
    var fails = false

    func profile() async throws -> ReadyProfile { ReadyProfile() }
    func pastEvents(from start: Date, to end: Date, city: String?, limit: Int) async throws -> [Event] {
        if fails { throw Failure() }
        return events
    }
    func myLoggedEventIDs() async throws -> Set<UUID> { [] }
    func hasPlans() async throws -> Bool { plans }
}

@MainActor
@Suite("ChecklistViewModel")
final class ChecklistViewModelTests {

    private let userID = UUID()
    private let reader = StubReader()
    private let store: ChecklistStore
    private let calendar: Calendar
    private let started: Date
    private var now: Date
    private var scheduled: [Date] = []
    private var cancels = 0
    private var isAllowed = true

    init() throws {
        store = ChecklistStore(defaults: try #require(UserDefaults(suiteName: "Checklist-\(UUID().uuidString)")))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Edmonton"))
        self.calendar = calendar
        started = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 21)))
        now = started
        reader.events = (0..<8).map { Self.event("\($0)") }
    }

    private static func event(_ name: String) -> Event {
        Event(id: UUID(), name: name, venueName: "V", venueCity: nil, startsAt: .now, year: 2026, source: "seed", sourceId: name)
    }

    private func band(_ event: Event? = nil, score: Int?) -> ProfileWristband {
        ProfileWristband(id: UUID(), score: score, serial: 1, event: event ?? Self.event("x"))
    }

    private func model() -> ChecklistViewModel {
        ChecklistViewModel(reader: reader, store: store, now: { self.now }, calendar: calendar,
                           schedule: { self.scheduled.append($0); return self.isAllowed }, cancel: { self.cancels += 1 })
    }

    private func begin(offered: [UUID] = []) {
        store.save(Checklist(startedAt: started, offered: offered), for: userID)
    }

    @Test("an account without a record never sees it")
    func noRecord() async {
        let model = model()
        await model.load(for: userID, wristbands: [])
        #expect(model.checklist == nil)
    }

    @Test("wristbands, a score and a plan tick the first three steps")
    func ticks() async {
        begin()
        let model = model()
        await model.load(for: userID, wristbands: [])
        #expect(ChecklistStep.allCases.allSatisfy { !model.isDone($0, []) })

        #expect(model.isDone(.collect, [band(score: nil)]))
        #expect(!model.isDone(.rate, [band(score: nil)]))
        #expect(model.isDone(.rate, [band(score: 0)]))

        reader.plans = true
        await model.load(for: userID, wristbands: [])
        #expect(model.isDone(.plan, []))
        // Dropping the plan later doesn't untick it.
        reader.plans = false
        await model.load(for: userID, wristbands: [])
        #expect(model.isDone(.plan, []))
    }

    @Test("the next shows skip what onboarding offered and what is in the stack")
    func freshShows() async {
        begin(offered: reader.events.prefix(2).map(\.id))
        let model = model()
        await model.load(for: userID, wristbands: [])
        #expect(model.available([])?.map(\.name) == ["2", "3", "4", "5", "6"])
        #expect(model.available([band(reader.events[2], score: 8)])?.map(\.name) == ["3", "4", "5", "6"])
    }

    @Test("the last step opens at midnight, not 24 hours later")
    func opensNextDay() async {
        begin()
        let model = model()
        await model.load(for: userID, wristbands: [])
        now = started.addingTimeInterval(3 * 3_600 - 1)
        #expect(!model.isOpen)
        now = started.addingTimeInterval(3 * 3_600)
        #expect(model.isOpen)
    }

    @Test("with nothing to look through the last step goes away; a failed read keeps it")
    func noShows() async {
        begin()
        reader.plans = true
        let done = [band(score: 9)]
        reader.fails = true
        let model = model()
        await model.load(for: userID, wristbands: done)
        #expect(model.showsFailed && model.steps(done).contains(.look) && model.checklist != nil)

        reader.fails = false
        reader.events = []
        await model.load(for: userID, wristbands: done)
        #expect(model.checklist == nil)
        #expect(store.load(for: userID) == nil)
    }

    @Test("looking last ends it; looking first keeps the other steps")
    func looking() async {
        begin()
        let model = model()
        await model.load(for: userID, wristbands: [])
        model.finishLooking([])
        #expect(model.isDone(.look, []) && model.checklist != nil && cancels == 1)

        reader.plans = true
        await model.load(for: userID, wristbands: [band(score: 9)])
        #expect(model.checklist == nil)
    }

    @Test("it ends after a week, and hiding it is for good")
    func ends() async {
        begin()
        let hidden = model()
        await hidden.load(for: userID, wristbands: [])
        hidden.end()
        await hidden.load(for: userID, wristbands: [])
        #expect(hidden.checklist == nil)

        begin()
        now = started.addingTimeInterval(7 * 86_400)
        let expired = model()
        await expired.load(for: userID, wristbands: [])
        #expect(expired.checklist == nil && store.load(for: userID) == nil)
    }

    @Test("the reminder is for 6 PM the next day and is only marked set when allowed")
    func reminder() async throws {
        begin()
        let model = model()
        await model.load(for: userID, wristbands: [])
        isAllowed = false
        #expect(await model.remind() == false)
        #expect(model.checklist?.isReminderSet == false)

        isAllowed = true
        #expect(await model.remind())
        #expect(store.load(for: userID)?.isReminderSet == true)
        let sixPM = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 18)))
        #expect(scheduled == [sixPM, sixPM])
    }

    @Test("a reminder tap that launches the app still opens Stack")
    func earlyTap() {
        let delegate = WristbandAppDelegate()
        var opened = 0
        delegate.reminderTapped()
        delegate.openStack = { opened += 1 }
        #expect(opened == 1)
        delegate.reminderTapped()
        #expect(opened == 2)
    }
}
