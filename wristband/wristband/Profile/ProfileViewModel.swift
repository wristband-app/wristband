//
//  ProfileViewModel.swift
//  wristband
//
//  State for the Profile screen (F5-01). Fetches header, wristbands and follow counts,
//  derives stats / taste cards / groups on change (stored, never computed in `body`),
//  and owns which groups are expanded.
//
//  F4-04 hook: `wristbands` is the single source of truth, keyed by `ProfileWristband.id`.
//  Removing or restoring a row only needs to mutate it; derived data follows via `didSet`.
//

import Foundation
import Observation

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
            expandedGroupIDs = []
            regroup()
        }
    }
    private(set) var expandedGroupIDs: Set<String> = []
    var refreshToast: WBToastContent?

    private let reader: any ProfileReader
    private let calendar: Calendar
    private let locale: Locale
    private var isLoading = false

    init(
        reader: (any ProfileReader)? = nil,
        calendar: Calendar = .current,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) {
        self.reader = reader ?? SupabaseProfileReader.live
        self.calendar = calendar
        self.locale = locale
    }

    var isEmpty: Bool { state == .loaded && wristbands.isEmpty }

    /// First load. `.loading` becomes `.loaded` or `.failed`.
    func load() async {
        guard !isLoading else { return }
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
            refreshToast = WBToastContent(message: "We couldn't refresh your profile.", variant: .error)
        } else {
            state = .failed
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func toggle(_ groupID: String) {
        if expandedGroupIDs.contains(groupID) {
            expandedGroupIDs.remove(groupID)
        } else {
            expandedGroupIDs.insert(groupID)
        }
    }

    func isExpanded(_ groupID: String) -> Bool { expandedGroupIDs.contains(groupID) }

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
            wristbands = newItems
            return true
        } catch {
            return false
        }
    }

    private func regroup() {
        groups = ProfileInsights.groups(wristbands, by: grouping, calendar: calendar)
    }
}
