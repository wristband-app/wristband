//
//  AgeGate.swift
//  wristband
//
//  Minimum age (13, LegalLinks.minimumAge) before sign-up. Neutral by design: it asks for a
//  birthday rather than "Are you 13?", and defaults to today so no qualifying date is
//  pre-filled. Only the outcome is kept, on this device, never the birthday. A "too young"
//  outcome sticks, so going back and picking another date doesn't get around it.
//

import Foundation
import Observation

nonisolated enum AgeGateStatus: String, Sendable {
    case unknown, passed, tooYoung
}

@MainActor
@Observable
final class AgeGateStore {

    static let defaultsKey = "wb.ageGate.status"

    private(set) var status: AgeGateStatus
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.status = AgeGateStatus(rawValue: defaults.string(forKey: Self.defaultsKey) ?? "") ?? .unknown
    }

    /// Whole years between `birthday` and `now`.
    nonisolated static func age(birthday: Date, now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: birthday, to: now).year ?? 0
    }

    /// Records the outcome for `birthday`. A previous "too young" is never overwritten.
    @discardableResult
    func confirm(birthday: Date, now: Date = .now, calendar: Calendar = .current) -> AgeGateStatus {
        guard status != .tooYoung else { return status }
        status = Self.age(birthday: birthday, now: now, calendar: calendar) >= LegalLinks.minimumAge ? .passed : .tooYoung
        defaults.set(status.rawValue, forKey: Self.defaultsKey)
        return status
    }
}
