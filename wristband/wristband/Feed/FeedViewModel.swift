//
//  FeedViewModel.swift
//  wristband
//
//  State for the Feed (F7-02). Load / refresh / retry follow `ProfileViewModel`: first load
//  moves `.loading` to `.loaded` or `.failed`; a refresh keeps what is on screen and toasts
//  when it fails.
//

import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class FeedViewModel {

    enum LoadState: Equatable { case loading, loaded, failed }

    private(set) var state: LoadState = .loading
    private(set) var items: [FeedPost] = []
    private(set) var isLoadingMore = false
    var hasMore: Bool { nextCursor != nil }
    private var nextCursor: FeedCursor?
    private(set) var feedGeneration = 0
    private(set) var stories: [DiscoverStory] = []
    private var completedStoryGeneration: Int?
    private static let pageSize = 50
    private(set) var ownWristbandCount = 0
    var toast: WBToastContent?
    /// Pushed onto Feed's NavigationStack. Cleared by NavigationStack on pop.
    var pushedEvent: Event?
    /// When true, the pushed event opens with its Log sheet up ("I was there too").
    private(set) var logOnOpen = false
    /// Drives the bell's orange dot. Cleared at once by `openActivity()`; refreshed on every fetch.
    private(set) var hasUnreadActivity = false
    /// Pushes Activity onto Feed's NavigationStack. Cleared by NavigationStack on pop.
    var isActivityPresented = false
    /// Pushes Friend profile onto Feed's NavigationStack. Cleared by NavigationStack on pop.
    var pushedFriend: FriendRef?
    /// No community posts and nothing of your own: the V4States "nothing collected" layout.
    var isNewAccount: Bool { state == .loaded && items.isEmpty && stories.isEmpty && ownWristbandCount == 0 }

    private let reader: any FeedReader
    private let activity: any ActivityReader
    private var isLoading = false
    /// Bumped when Activity opens, so an unread count fetched before the tap can't bring the dot back.
    private var unreadGeneration = 0

    private static let logger = Logger(subsystem: "com.wristband.wristband", category: "feed")

    init(
        reader: (any FeedReader)? = nil,
        activity: (any ActivityReader)? = nil
    ) {
        self.reader = reader ?? SupabaseFeedReader.live
        self.activity = activity ?? SupabaseActivityReader.live
    }

    /// True while any screen is pushed on top of the Feed. A true-to-false change is a pop.
    var hasPushedScreen: Bool { pushedEvent != nil || pushedFriend != nil || isActivityPresented }

    /// Ignored while an event, Activity or friend is already pushed (double taps, pill + band).
    func openEvent(_ event: Event, log: Bool = false) {
        guard pushedEvent == nil, pushedFriend == nil, !isActivityPresented else { return }
        logOnOpen = log
        pushedEvent = event
    }

    /// Ignored while an event, Activity or friend is already pushed.
    func openActivity() {
        guard pushedEvent == nil, pushedFriend == nil, !isActivityPresented else { return }
        unreadGeneration += 1
        hasUnreadActivity = false
        isActivityPresented = true
    }

    /// Ignored while an event, Activity or friend is already pushed.
    func openFriend(_ friend: FriendRef) {
        guard pushedEvent == nil, pushedFriend == nil, !isActivityPresented else { return }
        pushedFriend = friend
    }

    /// First load. Does nothing once content is showing: `.task` re-runs on every reappear,
    /// and `refresh()` keeps content on failure.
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
            toast = WBToastContent(message: "We couldn't refresh Feed.", variant: .error)
        } else {
            state = .failed
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Optional content loads separately so it never holds up the community feed.
    func loadStories() async {
        let generation = feedGeneration
        guard generation > 0, generation != completedStoryGeneration else { return }
        do {
            let rows = try await reader.stories()
            guard !Task.isCancelled, generation == feedGeneration else { return }
            stories = rows.filter { !$0.photos.isEmpty }
            completedStoryGeneration = generation
        } catch {
            guard !Task.isCancelled, generation == feedGeneration else { return }
            stories = []
            Self.logger.error("Could not refresh Discover stories")
        }
    }

    func loadMore() async {
        guard let cursor = nextCursor, !isLoading, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let generation = feedGeneration
        do {
            let page = try await reader.visibleFeed(after: cursor, limit: Self.pageSize)
            guard generation == feedGeneration else { return }
            var seen = Set(items.map(\.id))
            items.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            nextCursor = page.next
        } catch {
            guard generation == feedGeneration else { return }
            toast = WBToastContent(message: "We couldn't load more posts.", variant: .error)
        }
    }

    private func fetch() async -> Bool {
        feedGeneration += 1
        async let feed = reader.visibleFeed(after: nil, limit: Self.pageSize)
        async let count = reader.myWristbandCount()
        let generation = unreadGeneration
        async let unread = fetchHasUnread()
        do {
            let (page, newCount) = try await (feed, count)
            items = page.items
            ownWristbandCount = newCount
            nextCursor = page.next
            applyUnread(await unread, generation: generation)
            return true
        } catch {
            applyUnread(await unread, generation: generation)
            return false
        }
    }

    private func fetchHasUnread() async -> Bool {
        do {
            return try await activity.unreadCount() > 0
        } catch {
            Self.logger.error("Unread count failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Dropped when Activity opened while the count was in flight.
    private func applyUnread(_ hasUnread: Bool, generation: Int) {
        if generation == unreadGeneration { hasUnreadActivity = hasUnread }
    }
}
