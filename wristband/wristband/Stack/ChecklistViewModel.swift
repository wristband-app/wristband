//
//  ChecklistViewModel.swift
//  wristband
//
//  Which getting started steps are done. Wristbands come from Stack; plans and the next shows are
//  read here. It ends when every step is done, after a week, or when hidden.
//

import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class ChecklistViewModel {

    private(set) var checklist: Checklist?
    /// Shows for the last step. Nil until they load.
    private var shows: [Event]?
    private(set) var showsFailed = false
    var toast: WBToastContent?

    private var userID: UUID?
    private let reader: any ReadyEventsReader
    private let store: ChecklistStore
    private let now: () -> Date
    private let calendar: Calendar
    private let schedule: (Date) async throws -> Bool
    private let cancel: () -> Void
    private static let logger = Logger(subsystem: "com.wristband.wristband", category: "Checklist")

    init(
        reader: any ReadyEventsReader = SupabaseReadyEventsReader.live,
        store: ChecklistStore = ChecklistStore(),
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current,
        schedule: @escaping (Date) async throws -> Bool = ChecklistReminder.schedule,
        cancel: @escaping () -> Void = ChecklistReminder.cancel
    ) {
        self.reader = reader
        self.store = store
        self.now = now
        self.calendar = calendar
        self.schedule = schedule
        self.cancel = cancel
    }

    var isOpen: Bool { checklist.map { now() >= $0.opensAt(calendar) } ?? false }

    /// Never offers a show already in the stack: collecting it again would blank its rating.
    func available(_ wristbands: [ProfileWristband]) -> [Event]? {
        let logged = Set(wristbands.map(\.event.id))
        return shows?.filter { !logged.contains($0.id) }
    }

    /// The last step goes away when there is nothing to look through.
    func steps(_ wristbands: [ProfileWristband]) -> [ChecklistStep] {
        let hasNothing = checklist?.hasLooked != true && available(wristbands)?.isEmpty == true
        return ChecklistStep.allCases.filter { $0 != .look || !hasNothing }
    }

    func isDone(_ step: ChecklistStep, _ wristbands: [ProfileWristband]) -> Bool {
        switch step {
        case .collect: !wristbands.isEmpty
        case .rate: wristbands.contains { $0.score != nil }
        case .plan: checklist?.hasPlans == true
        case .look: checklist?.hasLooked == true
        }
    }

    func load(for userID: UUID?, wristbands: [ProfileWristband]) async {
        guard let userID else { return }
        self.userID = userID
        checklist = store.load(for: userID)
        guard let checklist else { return }
        guard now() < checklist.expiresAt(calendar) else { return end() }

        async let plans = checklist.hasPlans ? true : fetchPlans()
        async let next = checklist.hasLooked ? [] : fetchShows(excluding: Set(checklist.offered))
        let (hasPlans, found) = await (plans, next)
        // Hidden, or another account, while loading.
        guard self.userID == userID, self.checklist != nil else { return }
        if hasPlans { update { $0.hasPlans = true } }
        showsFailed = found == nil
        if let found { shows = found }
        endIfDone(wristbands)
    }

    func endIfDone(_ wristbands: [ProfileWristband]) {
        guard checklist != nil, steps(wristbands).allSatisfy({ isDone($0, wristbands) }) else { return }
        end()
    }

    func finishLooking(_ wristbands: [ProfileWristband]) {
        update { $0.hasLooked = true; $0.isReminderSet = false }
        cancel()
        endIfDone(wristbands)
    }

    /// Hides it for good.
    func end() {
        if let userID { store.remove(for: userID) }
        checklist = nil
        cancel()
    }

    /// False when notifications are turned off for the app.
    func remind() async -> Bool {
        guard let checklist,
              let date = calendar.date(bySettingHour: Checklist.reminderHour, minute: 0, second: 0, of: checklist.opensAt(calendar))
        else { return true }
        do {
            guard try await schedule(date) else { return false }
            // Hidden while iOS was asking.
            if self.checklist == nil { cancel() } else { update { $0.isReminderSet = true } }
        } catch {
            Self.logger.error("Reminder failed: \(error.localizedDescription)")
            toast = WBToastContent(message: "We couldn't set a reminder. Try again.", variant: .error)
        }
        return true
    }

    private func update(_ change: (inout Checklist) -> Void) {
        guard var checklist, let userID else { return }
        change(&checklist)
        self.checklist = checklist
        store.save(checklist, for: userID)
    }

    private func fetchPlans() async -> Bool {
        do { return try await reader.hasPlans() } catch {
            Self.logger.error("Plans failed: \(error.localizedDescription)")
            return false
        }
    }

    private func fetchShows(excluding offered: Set<UUID>) async -> [Event]? {
        do { return try await reader.offer(excluding: offered, now: now()) } catch {
            Self.logger.error("Next shows failed: \(error.localizedDescription)")
            return nil
        }
    }
}
