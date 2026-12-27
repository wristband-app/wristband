//
//  SearchStartViewModel.swift
//  wristband
//
//  Observable view-model for the search-start sheet (F2-02).
//  Loads the last seven days of events and checks which ones the user has already logged.
//  No Supabase SDK import — data access goes through the EventsReader and WristbandsReader
//  protocol seams.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "SearchStartViewModel")

// MARK: - SearchStartViewModel

/// State and logic for `SearchStartView`.
///
/// Injected dependencies (eventsReader, wristbandsReader, now, calendar) enable
/// deterministic unit tests without a Supabase connection.
@MainActor
@Observable
final class SearchStartViewModel {

    // MARK: - Observed state

    private(set) var events: [Event] = []
    private(set) var loggedScores: [UUID: Int?] = [:]
    private(set) var isLoading = false
    private(set) var lastError: String?

    // MARK: - Dependencies

    private let eventsReader: any EventsReader
    private let wristbandsReader: any WristbandsReader
    private let now: () -> Date
    private let calendar: Calendar
    private let limit: Int
    private let window: Duration

    // MARK: - Formatters

    /// Reused across relativeDay(for:) calls; locale is pinned to en_US_POSIX for
    /// deterministic test output. Calendar and timezone are updated per call site.
    private let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE"
        return f
    }()

    // MARK: - Init

    init(
        eventsReader: any EventsReader = SupabaseEventsReader(client: SupabaseClientProvider.shared),
        wristbandsReader: any WristbandsReader = SupabaseWristbandsReader(client: SupabaseClientProvider.shared),
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = Calendar(identifier: .gregorian),
        limit: Int = 7,
        window: Duration = .seconds(60 * 60 * 24 * 7)
    ) {
        self.eventsReader = eventsReader
        self.wristbandsReader = wristbandsReader
        self.now = now
        self.calendar = calendar
        self.limit = limit
        self.window = window
    }

    // MARK: - Load

    /// Fetches recent events and checks which ones the user has already logged.
    ///
    /// If only the wristbands lookup fails, `events` stays visible and `loggedScores`
    /// remains empty — every row offers Log (the honest fallback).
    /// If events load fails, `lastError` is set and the section shows an error message.
    func load() async {
        isLoading = events.isEmpty // a reload keeps the rows on screen
        lastError = nil

        do {
            let fetched = try await eventsReader.recent(limit: limit, within: window, now: now())
            events = fetched

            do {
                loggedScores = try await wristbandsReader.loggedScores(in: fetched.map(\.id))
            } catch {
                // Events loaded fine; wristbands lookup failed. Keep events visible,
                // leave loggedScores empty so every row offers Log (false-negative,
                // clears on next sheet open).
                logger.error("WristbandsReader.loggedScores failed (keeping events visible): \(error)")
                loggedScores = [:]
            }
        } catch {
            logger.error("EventsReader.recent failed: \(error)")
            lastError = "We couldn't load recent shows."
        }

        isLoading = false
    }

    // MARK: - Helpers

    /// Returns a human-readable relative day label for `date` relative to `now()`.
    ///
    /// - "Tonight" when `date`'s calendar day equals today's.
    /// - "Last night" for the previous calendar day.
    /// - Full weekday name (e.g. "Friday") for two to six days prior, or any older date.
    ///
    /// Uses the injected `calendar` and `en_US_POSIX` locale so tests are deterministic
    /// regardless of system timezone or locale.
    func relativeDay(for date: Date) -> String {
        let today = calendar.startOfDay(for: now())
        let eventDay = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: eventDay, to: today).day ?? 0

        switch days {
        case 0:
            return "Tonight"
        case 1:
            return "Last night"
        default:
            weekdayFormatter.calendar = calendar
            weekdayFormatter.timeZone = calendar.timeZone
            return weekdayFormatter.string(from: date)
        }
    }

    /// Returns `true` when the current user has already logged a wristband for `event`.
    func isLogged(_ event: Event) -> Bool {
        loggedScores.keys.contains(event.id)
    }

    func score(for event: Event) -> Int? { loggedScores[event.id] ?? nil }
}
