//
//  FeedViewModel.swift
//  wristband
//
//  State for the Feed (F7-02). Load / refresh / retry follow `ProfileViewModel`: first load
//  moves `.loading` to `.loaded` or `.failed`; a refresh keeps what is on screen and toasts
//  when it fails. The carousel is best-effort and never fails the feed.
//

import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class FeedViewModel {

    enum LoadState: Equatable { case loading, loaded, failed }

    private(set) var state: LoadState = .loading
    private(set) var items: [FeedItem] = []
    private(set) var thisWeek: [Event] = []
    /// Set only when the carousel shows that city's events.
    private(set) var thisWeekCity: String?
    var thisWeekTitle: String { thisWeekCity.map { "This week in \($0)" } ?? "This week" }
    private(set) var ownWristbandCount = 0
    var scope: FeedScope = .friends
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
    /// Nothing from friends and nothing of your own: the V4States "nothing collected" layout.
    var isNewAccount: Bool { state == .loaded && items.isEmpty && ownWristbandCount == 0 }

    private let reader: any FeedReader
    private let activity: any ActivityReader
    private let now: () -> Date
    private let calendar: Calendar
    private var isLoading = false
    /// Bumped when Activity opens, so an unread count fetched before the tap can't bring the dot back.
    private var unreadGeneration = 0

    private static let logger = Logger(subsystem: "com.wristband.wristband", category: "feed")

    init(
        reader: (any FeedReader)? = nil,
        activity: (any ActivityReader)? = nil,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.reader = reader ?? SupabaseFeedReader.live
        self.activity = activity ?? SupabaseActivityReader.live
        self.now = now
        self.calendar = calendar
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

    /// False when the feed or the own-wristband count failed. The carousel is optional.
    private func fetch() async -> Bool {
        let startOfToday = calendar.startOfDay(for: now())
        async let feed = reader.friendsFeed(limit: 50)
        async let count = reader.myWristbandCount()
        async let week = fetchThisWeek(from: startOfToday)
        let generation = unreadGeneration
        async let unread = fetchHasUnread()
        do {
            let (newItems, newCount) = try await (feed, count)
            items = newItems
            ownWristbandCount = newCount
            (thisWeek, thisWeekCity) = await week
            applyUnread(await unread, generation: generation)
            return true
        } catch {
            _ = await week
            applyUnread(await unread, generation: generation)
            return false
        }
    }

    /// The viewer's city when it has events this week, else everything. A failed city read means no city.
    private func fetchThisWeek(from start: Date) async -> (events: [Event], city: String?) {
        do {
            let city = try? await reader.myCity()
            if let city, !city.isEmpty,
               let local = try? await reader.thisWeek(from: start, days: 7, limit: 10, city: city),
               !local.isEmpty {
                return (local, city)
            }
            return (try await reader.thisWeek(from: start, days: 7, limit: 10, city: nil), nil)
        } catch {
            Self.logger.error("This week failed: \(error.localizedDescription)")
            return ([], nil)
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
