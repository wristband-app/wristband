//
//  ProfileViewModel.swift
//  wristband
//
//  State for the Profile screen (F5-01). Fetches header, wristbands and follow counts,
//  derives stats / taste cards / groups on change (stored, never computed in `body`),
//  and owns which groups are expanded.
//
//  F4-04: `wristbands` is the single source of truth, keyed by `ProfileWristband.id`.
//  Removing a row hides it locally and starts an Undo window; the server DELETE is sent
//  only when the window ends (delayed commit), so Undo never re-inserts a row and the
//  serial and `created_at` stay the same. Derived data follows through `didSet`.
//

import Foundation
import Observation
import Supabase

@MainActor
@Observable
final class ProfileViewModel {

    enum LoadState: Equatable { case loading, loaded, failed }

    private(set) var state: LoadState = .loading
    private(set) var header: ProfileHeader?
    /// Nil when the count query failed; the counts line is then hidden.
    private(set) var followCounts: FollowCounts?
    private(set) var wristbands: [ProfileWristband] = [] {
        didSet {
            stats = ProfileInsights.stats(wristbands)
            tasteCards = ProfileInsights.tasteCards(wristbands, calendar: calendar, locale: locale)
            regroup()
            // Keep open stacks open across a refresh; drop ids whose group vanished.
            expandedGroupIDs.formIntersection(groups.map(\.id))
        }
    }
    private(set) var stats = ProfileInsights.stats([])
    private(set) var tasteCards: [TasteCard] = []
    private(set) var groups: [WristbandGroup] = []
    var grouping: WristbandGrouping = .year {
        didSet {
            restoredID = nil
            expandedGroupIDs = []
            regroup()
        }
    }
    private(set) var expandedGroupIDs: Set<String> = []
    /// One toast for refresh errors, removal (Undo) and failed removal.
    var toast: WBToastContent?
    private(set) var pendingRemoval: PendingRemoval?
    /// The id that was just put back (Undo or failed delete). Rows with this id use the
    /// slide-in insertion transition. Cleared by the next toggle, grouping change or removal.
    private(set) var restoredID: UUID?
    /// Increments once per committed removal; drives the `.warning` haptic in ProfileView.
    private(set) var removalCount = 0
    /// Set by ProfileView from the environment store (nil in previews and tests).
    var pendingWrites: (any PendingWristbandDiscarding)?
    /// Set by ProfileView from the environment. WCAG 2.2.1: the Undo window is longer then.
    var isVoiceOverRunning = false

    /// Wraps a DELETE so it can finish if the app backgrounds. ProfileView installs the live one.
    var backgroundActivity: (String, () async -> Void) async -> Void = { _, work in await work() }

    private(set) var commitTask: Task<Void, Never>?
    private var inFlightDeleteIDs: Set<UUID> = []
    /// Confirmed deleted this session, so a stale GET can't flash the row back.
    private var deletedIDs: Set<UUID> = []

    private let reader: any ProfileReader
    private let deleter: any WristbandDeleter
    private let undoWindow: Duration
    private let voiceOverUndoWindow: Duration
    private let refreshFailureMessage: String
    private let calendar: Calendar
    private let locale: Locale
    private var isLoading = false

    init(
        reader: (any ProfileReader)? = nil,
        deleter: (any WristbandDeleter)? = nil,
        undoWindow: Duration = .seconds(5),
        voiceOverUndoWindow: Duration = .seconds(10),
        calendar: Calendar = .current,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        refreshFailureMessage: String = "We couldn't refresh your profile."
    ) {
        self.refreshFailureMessage = refreshFailureMessage
        self.reader = reader ?? SupabaseProfileReader.live
        self.deleter = deleter ?? PhotoCleanupWristbandDeleter(
            inner: SupabaseWristbandWriter(client: SupabaseClientProvider.shared),
            photos: SupabaseWristbandPhotoStore(client: SupabaseClientProvider.shared),
            currentUserID: { SupabaseClientProvider.shared?.auth.currentUser?.id }
        )
        self.undoWindow = undoWindow
        self.voiceOverUndoWindow = voiceOverUndoWindow
        self.calendar = calendar
        self.locale = locale
    }

    var isEmpty: Bool { state == .loaded && wristbands.isEmpty }

    /// First load. `.loading` becomes `.loaded` or `.failed`. Does nothing once content is showing:
    /// `.task` re-runs on every reappear, and `refresh()` keeps content on failure.
    func load() async {
        guard state != .loaded, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        state = await fetch() ? .loaded : .failed
    }

    /// Keeps what is on screen. A failure toasts when content is showing, else shows the error state.
    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if await fetch() {
            state = .loaded
        } else if state == .loaded {
            toast = WBToastContent(message: refreshFailureMessage, variant: .error)
        } else {
            state = .failed
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func toggle(_ groupID: String) {
        restoredID = nil
        if expandedGroupIDs.contains(groupID) {
            expandedGroupIDs.remove(groupID)
        } else {
            expandedGroupIDs.insert(groupID)
        }
    }

    func isExpanded(_ groupID: String) -> Bool { expandedGroupIDs.contains(groupID) }

    /// Replaces a wristband after an edit on the detail screen (F5-02). Ignored while not loaded,
    /// for unknown ids and for the wristband in its Undo window.
    func applyEdit(_ edited: ProfileWristband) {
        guard state == .loaded, edited.id != pendingRemoval?.item.id,
              let index = wristbands.firstIndex(where: { $0.id == edited.id }) else { return }
        restoredID = nil
        wristbands[index] = edited
    }

    // MARK: Removal (F4-04)

    /// The Undo window for the current accessibility state.
    var currentUndoWindow: Duration { isVoiceOverRunning ? voiceOverUndoWindow : undoWindow }

    /// Hides the wristband, starts the undo window and shows the Undo toast.
    func remove(_ id: UUID) {
        guard state == .loaded, id != pendingRemoval?.item.id,
              let index = wristbands.firstIndex(where: { $0.id == id }) else { return }
        // One undo slot: a second removal sends the first DELETE straight away.
        if let previous = takePendingRemoval() {
            Task { await commit(previous) }
        }
        restoredID = nil
        let item = wristbands.remove(at: index)
        pendingRemoval = PendingRemoval(item: item, index: index)
        removalCount += 1
        let window = currentUndoWindow
        toast = WBToastContent(
            message: "\(item.event.name) wristband removed",
            variant: .undo,
            actionTitle: "Undo",
            action: { [weak self] in self?.undo() },
            duration: window / .seconds(1)
        )
        commitTask = Task { [weak self] in
            try? await Task.sleep(for: window)
            guard !Task.isCancelled, let self else { return }
            // Drop our own handle first: takePendingRemoval() would cancel this very task,
            // and a cancelled task makes the DELETE request throw.
            self.commitTask = nil
            await self.commitPendingRemoval()
        }
    }

    /// Puts the pending wristband back. No-op once the window has closed.
    func undo() {
        guard let removal = pendingRemoval else { return }
        commitTask?.cancel()
        commitTask = nil
        pendingRemoval = nil
        putBack(removal)
        toast = nil
    }

    /// Ends the window now and sends the DELETE (timer expiry, leaving Profile, backgrounding).
    func commitPendingRemoval() async {
        guard let removal = takePendingRemoval() else { return }
        await commit(removal)
    }

    // MARK: Private

    /// Returns false when the profile or wristbands request failed. Follow counts are best-effort.
    private func fetch() async -> Bool {
        async let profile = reader.myProfile()
        async let items = reader.myWristbands()
        async let counts = try? reader.myFollowCounts()
        do {
            let (newHeader, newItems, newCounts) = try await (profile, items, counts)
            header = newHeader
            followCounts = newCounts
            let hiddenIDs = inFlightDeleteIDs.union(deletedIDs).union(pendingRemoval.map { [$0.item.id] } ?? [])
            wristbands = newItems.filter { !hiddenIDs.contains($0.id) }
            return true
        } catch {
            return false
        }
    }

    /// Ends the window without sending anything: clears the timer, the pending slot and its toast.
    private func takePendingRemoval() -> PendingRemoval? {
        guard let removal = pendingRemoval else { return nil }
        commitTask?.cancel()
        commitTask = nil
        pendingRemoval = nil
        if toast?.actionTitle == "Undo" { toast = nil }
        return removal
    }

    private func commit(_ removal: PendingRemoval) async {
        inFlightDeleteIDs.insert(removal.item.id)
        defer { inFlightDeleteIDs.remove(removal.item.id) }
        await backgroundActivity("wristband-delete") {
            do {
                try await deleter.delete(wristbandID: removal.item.id)
                deletedIDs.insert(removal.item.id)
                pendingWrites?.discard(eventID: removal.item.event.id)
            } catch {
                putBack(removal)
                toast = WBToastContent(message: "Couldn't remove. Try again.", variant: .error)
            }
        }
    }

    private func putBack(_ removal: PendingRemoval) {
        guard !wristbands.contains(where: { $0.id == removal.item.id }) else { return }
        restoredID = removal.item.id
        wristbands.insert(removal.item, at: min(removal.index, wristbands.count))
    }

    private func regroup() {
        groups = ProfileInsights.groups(wristbands, by: grouping, calendar: calendar)
    }
}
