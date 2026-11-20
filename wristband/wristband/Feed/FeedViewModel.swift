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
    private(set) var ownWristbandCount = 0
    var scope: FeedScope = .friends
    var toast: WBToastContent?

    /// Nothing from friends and nothing of your own: the V4States "nothing collected" layout.
    var isNewAccount: Bool { state == .loaded && items.isEmpty && ownWristbandCount == 0 }

    private let reader: any FeedReader
    private let now: () -> Date
    private let calendar: Calendar
    private var isLoading = false

    private static let logger = Logger(subsystem: "com.wristband.wristband", category: "feed")

    init(reader: (any FeedReader)? = nil, now: @escaping () -> Date = { Date() }, calendar: Calendar = .current) {
        self.reader = reader ?? SupabaseFeedReader.live
        self.now = now
        self.calendar = calendar
    }

    /// First load.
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
            toast = WBToastContent(message: "We couldn't refresh your feed.", variant: .error)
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
        do {
            let (newItems, newCount) = try await (feed, count)
            items = newItems
            ownWristbandCount = newCount
            thisWeek = await week
            return true
        } catch {
            _ = await week
            return false
        }
    }

    private func fetchThisWeek(from start: Date) async -> [Event] {
        do {
            return try await reader.thisWeek(from: start, days: 7, limit: 10)
        } catch {
            Self.logger.error("This week failed: \(error.localizedDescription)")
            return []
        }
    }
}
