//
//  ReadyStepViewModel.swift
//  wristband
//
//  Loads past shows to offer, keeps what you tap, and collects them unrated. Every read failure
//  degrades to "less content"; nothing here blocks finishing onboarding.
//

import Foundation
import Observation
import OSLog
import Supabase

nonisolated private let logger = Logger(subsystem: "com.wristband.wristband", category: "ReadyStep")

@MainActor
@Observable
final class ReadyStepViewModel {

    enum Phase: Equatable { case loading, loaded([Event]) }

    private(set) var phase: Phase = .loading
    /// In the order they were tapped, which is the order they stack.
    private(set) var picked: [Event] = []
    private(set) var isCollecting = false
    var toast: WBToastContent?

    /// Saves what couldn't be sent, as the Log flow does. Set by the view.
    var pendingStore: PendingWristbandWritesStore?

    private let reader: any ReadyEventsReader
    private let writer: any WristbandWriter
    private let currentUserID: () -> UUID?

    init(
        reader: any ReadyEventsReader,
        writer: any WristbandWriter = SupabaseWristbandWriter(client: SupabaseClientProvider.shared),
        currentUserID: @escaping () -> UUID? = { SupabaseClientProvider.shared?.auth.currentUser?.id }
    ) {
        self.reader = reader
        self.writer = writer
        self.currentUserID = currentUserID
    }

    func isPicked(_ event: Event) -> Bool { picked.contains(event) }

    func toggle(_ event: Event) {
        guard !isCollecting else { return }
        if let index = picked.firstIndex(of: event) { picked.remove(at: index) } else { picked.append(event) }
    }

    /// Collects every picked show without a score. Returns how many are safe (sent, or saved on this
    /// phone for later); nil when any was lost, which stay picked so the button can be tried again.
    func collect() async -> Int? {
        guard !isCollecting else { return nil }
        isCollecting = true
        defer { isCollecting = false }
        let total = picked.count
        for event in picked {
            let draft = LogDraft(eventID: event.id, score: nil, note: "", visibility: .friends)
            do {
                try await writer.saveKeepingWristband(draft)
            } catch {
                logger.error("collect failed: \(error.localizedDescription, privacy: .public)")
                guard !isWristbandWriteErrorPermanent(error), let userID = currentUserID(), let pendingStore,
                      (try? pendingStore.enqueue(draft, for: userID)) != nil else { continue }
            }
            picked.removeAll { $0 == event }
        }
        guard picked.isEmpty else {
            toast = WBToastContent(message: "We couldn't save \(picked.count == 1 ? "one" : "some") of those. Try again.",
                                   variant: .error)
            return nil
        }
        return total
    }

    func load(now: Date = .now) async {
        let profile: ReadyProfile
        do { profile = try await reader.profile() } catch {
            logger.error("profile read failed: \(error.localizedDescription, privacy: .public)")
            profile = ReadyProfile()
        }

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
