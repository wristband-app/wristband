//
//  Checklist.swift
//  wristband
//
//  "Start your stack": the getting started steps a new account sees on Stack. The last one opens
//  the next day. Design: docs/design/explore/GettingStarted.html.
//

import Foundation

/// What this phone remembers. No record means no checklist, so older accounts never see one.
struct Checklist: Codable, Equatable, Sendable {
    static let lifetimeDays = 7
    static let reminderHour = 18

    let startedAt: Date
    /// Shows onboarding already asked about.
    var offered: [UUID]
    var hasPlans = false
    var hasLooked = false
    var isReminderSet = false

    /// Midnight after the day it started.
    func opensAt(_ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: startedAt)) ?? startedAt.addingTimeInterval(86_400)
    }

    func expiresAt(_ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: Self.lifetimeDays, to: startedAt) ?? startedAt
    }
}

enum ChecklistStep: CaseIterable, Identifiable {
    case collect, rate, plan, look
    var id: Self { self }
}

/// One record per account, kept on sign-out.
nonisolated struct ChecklistStore {
    static let keyPrefix = "wb.checklist.v1."

    var defaults: UserDefaults = .standard

    private func key(_ userID: UUID) -> String { Self.keyPrefix + userID.uuidString.lowercased() }

    @MainActor func load(for userID: UUID) -> Checklist? {
        defaults.data(forKey: key(userID)).flatMap { try? JSONDecoder().decode(Checklist.self, from: $0) }
    }

    @MainActor func save(_ checklist: Checklist, for userID: UUID) {
        defaults.set(try? JSONEncoder().encode(checklist), forKey: key(userID))
    }

    func remove(for userID: UUID) {
        defaults.removeObject(forKey: key(userID))
    }
}
