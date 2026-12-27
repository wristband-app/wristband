//
//  WristbandDetailViewModel.swift
//  wristband
//
//  State for the Wristband detail screen (F5-02). The item comes from Profile; this loads
//  the event average and friends, ranks the wristband among the user's own, and saves edits
//  optimistically (revert on failure, enqueue offline on a transient error).
//

import Foundation
import Observation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "WristbandDetailViewModel")

@MainActor
@Observable
final class WristbandDetailViewModel {

    private(set) var item: ProfileWristband
    private(set) var rank: WristbandRank?
    private(set) var scoreState: SectionState<EventScore> = .loading
    private(set) var friendsState: SectionState<[FriendWristbandEntry]> = .loading
    private(set) var photosState: SectionState<[WristbandPhoto]> = .loading
    /// Who you said you went with. Empty when nobody, or when it couldn't load.
    private(set) var companions: [PersonResult] = []
    private(set) var isSaving = false
    /// The in-flight save, so callers (and tests) can await it.
    private(set) var saveTask: Task<Void, Never>?
    var toast: WBToastContent?
    var pendingWritesStore: (any PendingWristbandWriting)?

    private(set) var collection: [ProfileWristband]
    private let scoreReader: any EventScoreReader
    private let friendsReader: any FriendsEventWristbandsReader
    private let userWristbandReader: any UserWristbandReader
    private let photoRows: any WristbandPhotoRows
    private let photoSync: WristbandPhotoSync
    private let writer: any WristbandWriter
    private let companionStore: any CompanionStoring
    private let currentUserIDProvider: @MainActor @Sendable () -> UUID?
    private let onUpdate: (ProfileWristband) -> Void

    var prefill: LogDraftPrefill {
        var photos: [WristbandPhoto]?
        if case .loaded(let loaded) = photosState { photos = loaded }
        return LogDraftPrefill(
            score: item.score, note: item.note ?? "", visibility: item.visibility, serial: item.serial,
            wristbandID: item.id, photos: photos
        )
    }

    init(
        item: ProfileWristband,
        collection: [ProfileWristband],
        scoreReader: (any EventScoreReader)? = nil,
        friendsReader: (any FriendsEventWristbandsReader)? = nil,
        userWristbandReader: (any UserWristbandReader)? = nil,
        photoRows: (any WristbandPhotoRows)? = nil,
        photoSync: WristbandPhotoSync? = nil,
        writer: (any WristbandWriter)? = nil,
        companionStore: (any CompanionStoring)? = nil,
        currentUserIDProvider: (@MainActor @Sendable () -> UUID?)? = nil,
        onUpdate: @escaping (ProfileWristband) -> Void = { _ in }
    ) {
        self.item = item
        self.collection = collection
        self.rank = WristbandRanking.rank(of: item.id, in: collection)
        self.scoreReader = scoreReader ?? SupabaseEventScoreReader(client: SupabaseClientProvider.shared)
        self.friendsReader = friendsReader ?? SupabaseFriendsEventWristbandsReader(client: SupabaseClientProvider.shared)
        self.userWristbandReader = userWristbandReader ?? SupabaseUserWristbandReader(client: SupabaseClientProvider.shared)
        self.photoRows = photoRows ?? SupabaseWristbandPhotoRows(client: SupabaseClientProvider.shared)
        self.photoSync = photoSync ?? .live
        self.writer = writer ?? SupabaseWristbandWriter(client: SupabaseClientProvider.shared)
        self.companionStore = companionStore ?? SupabaseCompanionStore.live
        self.currentUserIDProvider = currentUserIDProvider ?? { SupabaseClientProvider.shared?.auth.currentUser?.id }
        self.onUpdate = onUpdate
    }

    /// Each section fails on its own.
    func load() async {
        if !scoreState.isLoaded { scoreState = .loading }
        if !friendsState.isLoaded { friendsState = .loading }
        if !photosState.isLoaded { photosState = .loading }
        async let score = fetchScore()
        async let friends = fetchFriends()
        async let photos = fetchPhotos()
        async let with: Void = loadCompanions()
        scoreState = await score.keepingLoaded(from: scoreState)
        friendsState = await friends.keepingLoaded(from: friendsState)
        photosState = await photos.keepingLoaded(from: photosState)
        await with
    }

    /// Optimistic edit. Persists in a task; reverts on failure, enqueues on a transient error.
    func save(_ draft: LogDraft, photos: LogPhotoChanges = .none) {
        guard !isSaving else { return }
        isSaving = true
        let original = item
        apply(item.edited(score: draft.score, note: draft.note, visibility: draft.visibility))

        saveTask = Task { [weak self] in
            guard let self else { return }
            defer { self.isSaving = false }
            do {
                try await self.writer.saveKeepingWristband(draft)
                if draft.companions != nil { await self.loadCompanions() }
                if !photos.isEmpty { await self.syncPhotos(photos) }
            } catch WristbandWriterError.notConfigured {
                self.revert(to: original, message: "Please sign in to save a wristband.")
            } catch {
                if isWristbandWriteErrorPermanent(error) {
                    logger.error("save: permanent writer error: \(error)")
                    self.revert(to: original, message: "We couldn't save your changes. Please try again.")
                    return
                }
                logger.error("save: transient writer error: \(error)")
                guard let userID = self.currentUserIDProvider(), let store = self.pendingWritesStore,
                      (try? store.enqueue(draft, for: userID)) != nil else {
                    self.revert(to: original, message: "We couldn't save your changes. Please try again.")
                    return
                }
                if let notice = LogPhotoNotice.queued(photos) {
                    self.toast = WBToastContent(message: "Saved offline. \(notice)", variant: .error)
                } else {
                    self.toast = WBToastContent(
                        message: "Saved offline. It'll sync when you're back online.", variant: .success
                    )
                }
            }
        }
    }

    /// Picks up a re-log made on the event screen. Never writes.
    func reloadOwnWristband() async {
        // A queued offline edit is newer than the server row; don't overwrite it.
        guard !isSaving, pendingWritesStore?.hasPendingWrite(for: item.event.id) != true else { return }
        guard let existing = try? await userWristbandReader.myWristband(for: item.event.id) else { return }
        await loadCompanions()
        photosState = await fetchPhotos().keepingLoaded(from: photosState)
        let visibility = LogVisibility(rawValue: existing.visibility) ?? .friends
        let candidate = item.edited(score: existing.score, note: existing.note ?? "", visibility: visibility)
        guard !isSaving, candidate != item else { return }
        apply(candidate)
    }

    // MARK: Private

    private func loadCompanions() async {
        if let loaded = try? await companionStore.companions(eventID: item.event.id) { companions = loaded }
    }

    private func syncPhotos(_ photos: LogPhotoChanges) async {
        let result: PhotoSyncResult
        if let ownerID = currentUserIDProvider() {
            result = await photoSync.apply(photos, wristbandID: item.id, ownerID: ownerID)
        } else {
            result = PhotoSyncResult(failedAdds: photos.added.count, failedRemovals: photos.removed.count)
        }
        photosState = await fetchPhotos().keepingLoaded(from: photosState)
        if let notice = LogPhotoNotice.posted(result) { toast = WBToastContent(message: notice, variant: .error) }
    }

    private func apply(_ edited: ProfileWristband) {
        item = edited
        if let index = collection.firstIndex(where: { $0.id == edited.id }) { collection[index] = edited }
        rank = WristbandRanking.rank(of: edited.id, in: collection)
        onUpdate(edited)
    }

    private func revert(to original: ProfileWristband, message: String) {
        apply(original)
        toast = WBToastContent(message: message, variant: .error)
    }

    private func fetchScore() async -> SectionState<EventScore> {
        do { return .loaded(try await scoreReader.score(for: item.event.id)) } catch {
            logger.error("EventScoreReader.score failed: \(error)")
            return .unavailable
        }
    }

    private func fetchPhotos() async -> SectionState<[WristbandPhoto]> {
        do { return .loaded(try await photoRows.photos(wristbandID: item.id)) } catch {
            logger.error("WristbandPhotoRows.photos failed: \(error)")
            return .unavailable
        }
    }

    private func fetchFriends() async -> SectionState<[FriendWristbandEntry]> {
        do { return .loaded(try await friendsReader.friends(at: item.event.id)) } catch {
            logger.error("FriendsEventWristbandsReader.friends failed: \(error)")
            return .unavailable
        }
    }
}
