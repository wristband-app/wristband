//
//  ReadyModel.swift
//  wristband
//
//  Pure rules for "Been to any of these?": which shows to offer.
//

import Foundation

/// What the Ready step reads from `profiles`. Nil means "not set".
struct ReadyProfile: Equatable, Sendable {
    var city: String?
}

enum ReadyModel {

    static let lookbackDays = 90
    static let queryLimit = 20
    static let rowCount = 5

    /// Local shows first, then the rest, without duplicates or shows already logged.
    static func pick(local: [Event], anywhere: [Event], logged: Set<UUID>, count: Int = rowCount) -> [Event] {
        var seen = logged
        return (local + anywhere).filter { seen.insert($0.id).inserted }.prefix(count).map { $0 }
    }

    /// "Collect 2 wristbands", or a way out when none are picked.
    static func ctaTitle(picked: Int) -> String {
        switch picked {
        case 0: "None of these"
        case 1: "Collect 1 wristband"
        default: "Collect \(picked) wristbands"
        }
    }
}
