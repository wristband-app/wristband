//
//  EventDetailViewModel.swift
//  wristband
//
//  Observable view model for the B08 Event Detail screen (F3-01) and log
//  persistence (F4-02).
//  Owns loading of score, friends, saved state, and prefill via injected seams.
//  Owns the collect action: insert-or-update via WristbandWriter, offline fallback
//  via PendingWristbandWritesStore.
//  Supabase is imported for the default currentUserIDProvider closure only;
//  all other data access goes through the seam protocols.
//

import Foundation
import Observation
import OSLog
import Supabase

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

    var isLoaded: Bool { if case .loaded = self { true } else { false } }

    /// A failed refetch keeps what is already showing.
    func keepingLoaded(from previous: SectionState<T>) -> SectionState<T> {
        if case .unavailable = self, previous.isLoaded { return previous }
        return self
    }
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

    /// Pre-fill values loaded from the user's existing wristband, if any.
    /// `nil` on first load or when the reader fails.
    private(set) var prefill: LogDraftPrefill?

    /// `true` when the last own-wristband lookup threw (as opposed to finding none).
    private(set) var prefillLookupFailed = false

    /// `true` once the first `load()` has finished, so the own-wristband lookup has an answer.
    private(set) var isLookupSettled = false

    /// `true` while `prepareLogSheet()` is retrying the lookup; extra taps are ignored.
    private(set) var isRetryingLookup = false

    /// Toast shown after a collect attempt (error cases only; success/queued use Reveal).
    var collectToast: WBToastContent?

    /// Outcome of the most recent collect attempt.
    /// Non-nil causes `EventDetailView` to present `RevealView`. Cleared by `clearRevealState()`.
    private(set) var lastOutcome: LogOutcome?

    /// The wristband to show on `RevealView`. Set alongside `lastOutcome` on success/queued paths.
    /// Cleared by `clearRevealState()`.
    private(set) var collectedWristband: Wristband?

    /// `true` while a collect is in flight; additional taps are ignored.
    private(set) var collectInFlight: Bool = false

    /// Plain-language note about photos that didn't attach. Shown on Reveal; set before `lastOutcome`.
    private(set) var photoNotice: String?

    // MARK: - Dependencies

    let event: Event
    private let artistClient: any EventArtistClient
    private let onArtistFollowChanged: ((ArtistRef) -> Void)?
    private let scoreReader: any EventScoreReader
    private let friendsReader: any FriendsEventWristbandsReader
    private let savedEventsClient: any SavedEventsClient
    private let userWristbandReader: any UserWristbandReader
    private let wristbandWriter: any WristbandWriter
    private let photoRows: any WristbandPhotoRows
    private let photoSync: WristbandPhotoSync
    private let currentUserIDProvider: @MainActor @Sendable () -> UUID?

    /// Set by `EventDetailView` after the view appears (via `.task`). `nil` only
    /// in test suites that do not exercise the collect path.
    var pendingWritesStore: (any PendingWristbandWriting)?

    // MARK: - Init

    /// - Parameters:
    ///   - event: The event whose detail is being shown.
    ///   - scoreReader: Inject a stub in tests. Defaults to `SupabaseEventScoreReader`.
    ///   - friendsReader: Inject a stub in tests. Defaults to `SupabaseFriendsEventWristbandsReader`.
    ///   - savedEventsClient: Inject a stub in tests. Defaults to `SupabaseSavedEventsClient`.
    ///   - userWristbandReader: Inject a stub in tests. Defaults to `SupabaseUserWristbandReader`.
    ///   - wristbandWriter: Inject a stub in tests. Defaults to `SupabaseWristbandWriter`.
    ///   - currentUserIDProvider: Closure returning the signed-in user's ID.
    ///     Defaults to reading from `SupabaseClientProvider.shared`. Override in tests.
    init(
        event: Event,
        artistClient: (any EventArtistClient)? = nil,
        onArtistFollowChanged: ((ArtistRef) -> Void)? = nil,
        scoreReader: (any EventScoreReader)? = nil,
        friendsReader: (any FriendsEventWristbandsReader)? = nil,
        savedEventsClient: (any SavedEventsClient)? = nil,
        userWristbandReader: (any UserWristbandReader)? = nil,
        wristbandWriter: (any WristbandWriter)? = nil,
        photoRows: (any WristbandPhotoRows)? = nil,
        photoSync: WristbandPhotoSync? = nil,
        currentUserIDProvider: (@MainActor @Sendable () -> UUID?)? = nil
    ) {
        self.event = event
        self.artistClient = artistClient ?? SupabaseSearchRepository.live
        self.onArtistFollowChanged = onArtistFollowChanged
        self.scoreReader = scoreReader ?? SupabaseEventScoreReader(
            client: SupabaseClientProvider.shared
        )
        self.friendsReader = friendsReader ?? SupabaseFriendsEventWristbandsReader(
            client: SupabaseClientProvider.shared
        )
        self.savedEventsClient = savedEventsClient ?? SupabaseSavedEventsClient(
            client: SupabaseClientProvider.shared
        )
        self.userWristbandReader = userWristbandReader ?? SupabaseUserWristbandReader(
            client: SupabaseClientProvider.shared
        )
        self.wristbandWriter = wristbandWriter ?? SupabaseWristbandWriter(
            client: SupabaseClientProvider.shared
        )
        self.photoRows = photoRows ?? SupabaseWristbandPhotoRows(client: SupabaseClientProvider.shared)
        self.photoSync = photoSync ?? .live
        self.currentUserIDProvider = currentUserIDProvider ?? {
            SupabaseClientProvider.shared?.auth.currentUser?.id
        }
    }

    // MARK: - Artist follow

    private(set) var artistState: SectionState<ArtistRef> = .loading
    private(set) var artistWriteInFlight = false

    var artistName: String? {
        guard let name = event.artistName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else { return nil }
        return name
    }

    func loadArtist() async {
        guard let artistName, !artistWriteInFlight else { return }
        artistState = .loading
        do {
            let artist = try await artistClient.artist(named: artistName)
            guard !Task.isCancelled else { return }
            artistState = .loaded(artist)
        } catch {
            guard !Task.isCancelled else { return }
            artistState = .unavailable
        }
    }

    func toggleArtistFollow() async {
        guard case .loaded(let current) = artistState, !artistWriteInFlight else { return }
        artistWriteInFlight = true
        defer { artistWriteInFlight = false }
        var updated = current
        updated.isFollowing.toggle()
        artistState = .loaded(updated)
        do {
            updated.isFollowing = try await artistClient.setFollowing(updated.isFollowing, artistID: current.id)
            artistState = .loaded(updated)
            onArtistFollowChanged?(updated)
        } catch {
            artistState = .loaded(current)
            saveError = WBToastContent(message: "Couldn’t update who you follow. Try again.", variant: .error)
        }
    }

    // MARK: - Load

    /// Runs four concurrent requests and updates section states.
    ///
    /// Each section fails independently. Called from the view's `.task` modifier.
    func load() async {
        if !scoreState.isLoaded { scoreState = .loading }
        if !friendsState.isLoaded { friendsState = .loading }
        prefill = nil
        prefillLookupFailed = false
        isLookupSettled = false

        async let scoreTask = fetchScoreState()
        async let friendsTask = fetchFriendsState()
        async let savedTask = fetchSavedState()
        async let prefillTask = fetchPrefillState()

        scoreState = await scoreTask.keepingLoaded(from: scoreState)
        friendsState = await friendsTask.keepingLoaded(from: friendsState)
        isSaved = await savedTask
        prefill = await prefillTask
        isLookupSettled = true
    }

    /// Manual "I was there". After a failed lookup it tries the own-wristband lookup once more, then
    /// opens either way: a show must be loggable with no signal. `collect` marks a draft made without
    /// an answer so it can't blank an existing wristband. False only for a tap that should be ignored.
    func prepareLogSheet() async -> Bool {
        guard isLookupSettled, !isRetryingLookup else { return false }
        guard prefillLookupFailed else { return true }
        isRetryingLookup = true
        defer { isRetryingLookup = false }
        prefillLookupFailed = false
        prefill = await fetchPrefillState()
        return true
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

    // MARK: - Collect

    /// Saves the log draft to Supabase, or enqueues it for later if offline.
    ///
    /// - Debounces re-entrant calls while `collectInFlight == true`.
    /// - On success: sets `lastOutcome = .posted`, `collectedWristband`, no toast.
    ///   `EventDetailView` observes `lastOutcome` and presents `RevealView`.
    /// - On transient error → enqueue: sets `lastOutcome = .queued`, `collectedWristband`, no toast.
    ///   The offline message lives inside `RevealView` when `outcome == .queued`.
    /// - On `WristbandWriterError.notConfigured`: shows a sign-in prompt toast without
    ///   enqueueing (no userID to scope the queue to). `lastOutcome` unchanged.
    /// - On permanent error or enqueue failure: shows an error toast. `lastOutcome` unchanged.
    ///
    /// Photo changes run only after the wristband posted, and finish before `lastOutcome` is set so
    /// Reveal arrives with its final notice. They are never queued offline.
    @discardableResult
    func collect(_ draft: LogDraft, photos: LogPhotoChanges = .none) -> Task<Void, Never>? {
        guard !collectInFlight else { return nil }
        collectInFlight = true
        var draft = draft
        draft.keepsExistingValues = prefillLookupFailed

        let task = Task { [weak self, draft] in
            guard let self else { return }
            defer { self.collectInFlight = false }
            do {
                try await self.wristbandWriter.saveKeepingWristband(draft)
                self.reconcileQueuedWrite(with: draft)
                if !photos.isEmpty { await self.syncPhotos(photos) }
                self.prefillLookupFailed = false
                self.prefill = await self.fetchPrefillState()
                self.collectedWristband = self.makeCollectedWristband(from: draft)
                self.lastOutcome = .posted
                // No success toast — RevealView surfaces the outcome instead.
            } catch WristbandWriterError.notConfigured {
                // No active session — cannot enqueue (no userID to scope the row).
                self.collectToast = WBToastContent(
                    message: "Please sign in to save a wristband.",
                    variant: .error
                )
                logger.error("collect: WristbandWriter.notConfigured — user not signed in")
            } catch {
                if isWristbandWriteErrorPermanent(error) {
                    // Permanent error (constraint / RLS / data exception) — do not enqueue;
                    // retrying will never succeed for this draft.
                    logger.error("collect: permanent writer error — not enqueueing: \(error)")
                    self.collectToast = WBToastContent(
                        message: "We couldn't save your wristband. Please try again.",
                        variant: .error
                    )
                } else {
                    logger.error("collect: transient writer error: \(error)")
                    guard let userID = self.currentUserIDProvider() else {
                        // User signed out between tap and error — treat as notConfigured.
                        self.collectToast = WBToastContent(
                            message: "Please sign in to save a wristband.",
                            variant: .error
                        )
                        return
                    }
                    guard let store = self.pendingWritesStore else {
                        self.collectToast = WBToastContent(
                            message: "We couldn't save your wristband. Please try again.",
                            variant: .error
                        )
                        return
                    }
                    do {
                        try store.enqueue(draft, for: userID)
                        self.photoNotice = LogPhotoNotice.queued(photos)
                        self.collectedWristband = self.makeCollectedWristband(from: draft)
                        self.lastOutcome = .queued
                        // No offline toast — the offline message lives inside RevealView.
                    } catch {
                        // SwiftData save failed — the row was not persisted.
                        logger.error("collect: enqueue failed — draft not persisted: \(error)")
                        self.collectToast = WBToastContent(
                            message: "We couldn't save your wristband. Please try again.",
                            variant: .error
                        )
                    }
                }
            }
        }
        return task
    }

    /// An older queued draft must not overwrite what was just saved. A full draft replaces it; a
    /// blank-start one is merged in, so the queued values it didn't touch still get sent.
    private func reconcileQueuedWrite(with draft: LogDraft) {
        guard let store = pendingWritesStore, store.hasPendingWrite(for: draft.eventID) else { return }
        guard draft.keepsExistingValues, let userID = currentUserIDProvider() else {
            return store.discard(eventID: draft.eventID)
        }
        do {
            try store.enqueue(draft, for: userID)
        } catch {
            logger.error("collect: queued draft not merged: \(error)")
        }
    }

    /// Writes the photo changes for a posted wristband.
    private func syncPhotos(_ photos: LogPhotoChanges) async {
        let ownerID = currentUserIDProvider()
        var wristbandID = prefill?.wristbandID
        if wristbandID == nil {
            wristbandID = (try? await userWristbandReader.myWristband(for: event.id))?.id
        }
        let result: PhotoSyncResult
        if let ownerID, let wristbandID {
            result = await photoSync.apply(photos, wristbandID: wristbandID, ownerID: ownerID)
        } else {
            result = PhotoSyncResult(failedAdds: photos.added.count, failedRemovals: photos.removed.count)
        }
        photoNotice = LogPhotoNotice.posted(result)
    }

    // MARK: - Reveal state

    /// Clears the Reveal presentation state so re-opening the event does not re-present Reveal.
    ///
    /// Called by `EventDetailView` in the `fullScreenCover`'s `onDismiss` and from the
    /// Reveal Done callback, ensuring `lastOutcome` is nil whenever the cover is not shown.
    func clearRevealState() {
        lastOutcome = nil
        collectedWristband = nil
        photoNotice = nil
    }

    // MARK: - Private helpers

    /// Builds the `Wristband` value shown on `RevealView` from the collected draft.
    ///
    /// Uses the event's metadata and the draft's score. The serial comes from `prefill`
    /// (available on the edit path) and is nil on new collects because the DB-assigned
    /// serial is not fetched back (A5 — deferred to F11).
    private func makeCollectedWristband(from draft: LogDraft) -> Wristband {
        Wristband(
            eventName: event.name,
            venueName: event.venueName,
            date: event.startsAt,
            score: draft.score,
            serial: prefill?.serial,
            eventID: event.id
        )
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

    private func fetchPrefillState() async -> LogDraftPrefill? {
        do {
            guard let existing = try await userWristbandReader.myWristband(for: event.id) else {
                return nil
            }
            var photos: [WristbandPhoto]? = []
            if let wristbandID = existing.id {
                do {
                    photos = try await photoRows.photos(wristbandID: wristbandID)
                } catch {
                    logger.error("WristbandPhotoRows.photos failed (photos read-only): \(error)")
                    photos = nil
                }
            }
            return LogDraftPrefill(
                score: existing.score,
                note: existing.note ?? "",
                visibility: LogVisibility(rawValue: existing.visibility) ?? .friends,
                serial: existing.serial,
                wristbandID: existing.id,
                photos: photos
            )
        } catch {
            logger.error("UserWristbandReader.myWristband failed (no prefill): \(error)")
            prefillLookupFailed = true
            return nil
        }
    }
}
