//
//  ReadyStepViewModel.swift
//  wristband
//
//  F9-07: loads the greeting name and up to three past shows to offer. Every read failure
//  degrades to "less content"; nothing here blocks finishing onboarding.
//

import Foundation
import Observation
import OSLog

nonisolated private let logger = Logger(subsystem: "com.wristband.wristband", category: "ReadyStep")

@MainActor
@Observable
final class ReadyStepViewModel {

    enum Phase: Equatable { case loading, loaded([Event]) }

    private(set) var phase: Phase = .loading
    private(set) var greetingName: String?

    private let reader: any ReadyEventsReader

    init(reader: any ReadyEventsReader) {
        self.reader = reader
    }

    func load(now: Date = .now) async {
        let profile: ReadyProfile
        do { profile = try await reader.profile() } catch {
            logger.error("profile read failed: \(error.localizedDescription, privacy: .public)")
            profile = ReadyProfile()
        }
        greetingName = ReadyModel.greetingName(displayName: profile.displayName, username: profile.username)

        let start = Calendar.current.date(byAdding: .day, value: -ReadyModel.lookbackDays, to: now)
            ?? now.addingTimeInterval(-Double(ReadyModel.lookbackDays) * 86_400)
        let city = profile.city?.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = ReadyModel.queryLimit
        let reader = reader

        do {
            async let local: [Event] = (city?.isEmpty == false)
                ? reader.pastEvents(from: start, to: now, city: city, limit: limit) : []
            async let anywhere = reader.pastEvents(from: start, to: now, city: nil, limit: limit)
            async let logged: Set<UUID> = {
                do { return try await reader.myLoggedEventIDs() } catch {
                    logger.error("logged ids read failed: \(error.localizedDescription, privacy: .public)")
                    return []
                }
            }()
            phase = .loaded(ReadyModel.pick(local: try await local, anywhere: try await anywhere, logged: await logged))
        } catch {
            logger.error("events read failed: \(error.localizedDescription, privacy: .public)")
            phase = .loaded([])
        }
    }
}
