//
//  EventDetailViewModel.swift
//  wristband
//
//  Observable view model for the B08 Event Detail screen (F3-01).
//  Owns loading of score, friends, and saved state via injected protocol seams.
//  No Supabase SDK import — all data access goes through the seam protocols.
//

import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "EventDetailViewModel")

// MARK: - SectionState

/// Generic state machine for async sections in the event-detail screen.
///
/// `.loading` is the initial state. Each section transitions independently to
/// `.loaded` or `.unavailable` so a failure in one section does not block others.
enum SectionState<T> {
    case loading
    case loaded(T)
    case unavailable
}

// MARK: - EventDetailViewModel

/// State and logic for the B08 Event Detail screen.
///
/// Injected dependencies enable deterministic unit tests without a Supabase connection.
@MainActor
@Observable
final class EventDetailViewModel {

    // MARK: - Observed state

    /// Section state for the aggregate score + histogram.
    private(set) var scoreState: SectionState<EventScore> = .loading

    /// Section state for the friends-who-were-there list.
    private(set) var friendsState: SectionState<[FriendWristbandEntry]> = .loading

    /// Whether the current user has bookmarked this event.
    var isSaved: Bool = false

    /// Error toast to display on save failure. Set to `nil` after the toast dismisses.
    var saveError: WBToastContent?

    /// `true` while a save toggle is in flight; additional taps are ignored.
    private(set) var savedToggleInFlight: Bool = false

    // MARK: - Dependencies

    let event: Event
    private let scoreReader: any EventScoreReader
    private let friendsReader: any FriendsEventWristbandsReader
    private let savedEventsClient: any SavedEventsClient

    // MARK: - Init

    /// - Parameters:
    ///   - event: The event whose detail is being shown.
    ///   - scoreReader: Inject a stub in tests. Defaults to `SupabaseEventScoreReader`.
    ///   - friendsReader: Inject a stub in tests. Defaults to `SupabaseFriendsEventWristbandsReader`.
    ///   - savedEventsClient: Inject a stub in tests. Defaults to `SupabaseSavedEventsClient`.
    init(
        event: Event,
        scoreReader: (any EventScoreReader)? = nil,
        friendsReader: (any FriendsEventWristbandsReader)? = nil,
        savedEventsClient: (any SavedEventsClient)? = nil
    ) {
        self.event = event
        self.scoreReader = scoreReader ?? SupabaseEventScoreReader(
            client: SupabaseClientProvider.shared
        )
        self.friendsReader = friendsReader ?? SupabaseFriendsEventWristbandsReader(
            client: SupabaseClientProvider.shared
        )
        self.savedEventsClient = savedEventsClient ?? SupabaseSavedEventsClient(
            client: SupabaseClientProvider.shared
        )
    }

    // MARK: - Load

    /// Runs three concurrent requests (score, friends, saved) and updates section states.
    ///
    /// Each section fails independently: a score-reader failure leaves friends and saved
    /// unaffected. Called from the view's `.task` modifier.
    func load() async {
        scoreState = .loading
        friendsState = .loading

        async let scoreTask = fetchScoreState()
        async let friendsTask = fetchFriendsState()
        async let savedTask = fetchSavedState()

        scoreState = await scoreTask
        friendsState = await friendsTask
        isSaved = await savedTask
    }

    // MARK: - Save toggle

    /// Optimistically flips `isSaved` and writes to `saved_events`.
    ///
    /// On failure: reverts `isSaved`, sets `saveError`, and logs via OSLog.
    /// Debounces by ignoring taps while `savedToggleInFlight == true`.
    func toggleSaved() {
        guard !savedToggleInFlight else { return }
        savedToggleInFlight = true
        let newSavedState = !isSaved
        isSaved = newSavedState // Optimistic flip

        Task { [weak self] in
            guard let self else { return }
            defer { self.savedToggleInFlight = false }
            do {
                try await self.savedEventsClient.setSaved(eventID: self.event.id, saved: newSavedState)
            } catch {
                self.isSaved = !newSavedState // Revert
                self.saveError = WBToastContent(
                    message: "We couldn't save this show. Please try again.",
                    variant: .error
                )
                logger.error("SavedEventsClient.setSaved failed: \(error)")
            }
        }
    }

    // MARK: - Private fetch helpers

    private func fetchScoreState() async -> SectionState<EventScore> {
        do {
            let score = try await scoreReader.score(for: event.id)
            return .loaded(score)
        } catch {
            logger.error("EventScoreReader.score failed: \(error)")
            return .unavailable
        }
    }

    private func fetchFriendsState() async -> SectionState<[FriendWristbandEntry]> {
        do {
            let friends = try await friendsReader.friends(at: event.id)
            return .loaded(friends)
        } catch {
            logger.error("FriendsEventWristbandsReader.friends failed: \(error)")
            return .unavailable
        }
    }

    private func fetchSavedState() async -> Bool {
        do {
            return try await savedEventsClient.isSaved(eventID: event.id)
        } catch {
            logger.error("SavedEventsClient.isSaved failed (assuming false): \(error)")
            return false
        }
    }
}
