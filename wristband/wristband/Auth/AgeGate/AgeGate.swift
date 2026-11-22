//
//  AgeGate.swift
//  wristband
//
//  Minimum age (13, LegalLinks.minimumAge) before sign-up. Neutral by design: it asks for a
//  birthday rather than "Are you 13?", and defaults to today so no qualifying date is
//  pre-filled. Only a pass is kept, on this device, never the birthday. "Too young" is told to
//  the user and forgotten, so they are asked again on the next sign-in.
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
        let stored = defaults.string(forKey: Self.defaultsKey)
        self.status = stored == AgeGateStatus.passed.rawValue ? .passed : .unknown
        // A "tooYoung" saved by an earlier version is cleared so that device can try again.
        if let stored, stored != AgeGateStatus.passed.rawValue { defaults.removeObject(forKey: Self.defaultsKey) }
    }

    /// Whole years between `birthday` and `now`.
    nonisolated static func age(birthday: Date, now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.year], from: birthday, to: now).year ?? 0
    }

    /// Returns the outcome for `birthday`. Only a pass is stored; "too young" is not.
    @discardableResult
    func confirm(birthday: Date, now: Date = .now, calendar: Calendar = .current) -> AgeGateStatus {
        guard Self.age(birthday: birthday, now: now, calendar: calendar) >= LegalLinks.minimumAge else { return .tooYoung }
        status = .passed
        defaults.set(status.rawValue, forKey: Self.defaultsKey)
        return .passed
    }
}
