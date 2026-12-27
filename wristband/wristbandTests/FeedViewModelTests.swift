//
//  FeedViewModelTests.swift
//  wristbandTests
//
//  F7-02: load / refresh / retry, the new-account decision, pagination and navigation.
//

import Testing
import Foundation
@testable import wristband

/// Canned `FeedReader` with result switches, call counters and an optional gate on `visibleFeed`.
final class StubFeedReader: FeedReader, @unchecked Sendable {
    struct StubError: Error {}

    var feed: Result<[FeedPost], Error> = .success([])
    var storyResult: Result<[DiscoverStory], Error> = .success([])
    private(set) var storyCalls = 0
    func stories() async throws -> [DiscoverStory] {
        storyCalls += 1
        return try storyResult.get()
    }

    var next: FeedCursor?
    private(set) var cursors: [FeedCursor?] = []
    private(set) var feedCalls = 0
    private(set) var feedLimits: [Int] = []
    /// When set, `visibleFeed` waits for `release()` before returning.
    var gated = false
    private var continuation: CheckedContinuation<Void, Never>?

    func visibleFeed(after cursor: FeedCursor?, limit: Int) async throws -> FeedPage {
        cursors.append(cursor)
        feedCalls += 1
        feedLimits.append(limit)
        if gated { await withCheckedContinuation { continuation = $0 } }
        return FeedPage(items: try feed.get(), next: next)
    }

    var unlogged: [Event] = []
    private(set) var askedRange: Range<Date>?
    func unloggedShows(from start: Date, to end: Date) async throws -> [Event] {
        askedRange = start..<end
        return unlogged
    }

    var loggedIDs: Set<UUID> = []
    func logged(in eventIDs: [UUID]) async throws -> Set<UUID> { loggedIDs.intersection(eventIDs) }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
@Suite("FeedViewModel")
struct FeedViewModelTests {

    private static let now = ISO8601DateFormatter().date(from: "2026-11-18T15:30:00Z")!

    private static let items = FeedFixtures.items(now: now).map(FeedPost.community)

    private func makeModel(_ reader: StubFeedReader) -> FeedViewModel {
        FeedViewModel(reader: reader, activity: StubActivityReader())
    }

    private func makeModel(_ reader: StubFeedReader, unread: StubActivityReader) -> FeedViewModel {
        FeedViewModel(reader: reader, activity: unread)
    }

    private func loadedReader() -> StubFeedReader {
        let reader = StubFeedReader()
        reader.feed = .success(Self.items)
        return reader
    }

    @Test("shows you already logged are known, so the feed doesn't ask again")
    func loggedShows() async {
        let reader = loadedReader()
        reader.loggedIDs = [Self.items[0].event.id]
        let model = makeModel(reader)
        await model.load()
        #expect(model.logged == [Self.items[0].event.id])
        reader.loggedIDs = []
        await model.refresh()
        #expect(model.logged.isEmpty)
    }

    @Test func optionalStoriesRefreshIndependentlyAndDropStalePhotos() async throws {
        let reader = StubFeedReader()
        let model = makeModel(reader)
        let event = try #require(Self.items.first?.event)
        let photo = WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "sample", position: 0)
        let story = DiscoverStory(event: event, photos: [photo])
        reader.storyResult = .success([DiscoverStory(event: event, photos: []), story])
        await model.load()
        await model.loadStories()
        await model.loadStories()
        #expect(reader.storyCalls == 1)
        #expect(model.stories == [story])
        reader.feed = .success(Self.items)
        reader.storyResult = .failure(StubFeedReader.StubError())
        await model.refresh()
        await model.loadStories()
        #expect(model.stories.isEmpty)
        #expect(model.items == Self.items)
        #expect(model.state == .loaded)
    }

    @Test("load success: items in reader order")
    func loadSuccess() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        #expect(model.state == .loading)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
    }

    @Test("a feed failure on first load is .failed")
    func firstLoadFailure() async {
        let feedFails = loadedReader()
        feedFails.feed = .failure(StubFeedReader.StubError())
        let first = makeModel(feedFails)
        await first.load()
        #expect(first.state == .failed)
        #expect(first.items.isEmpty)
    }

    @Test("asks about a finished show you saved, and never again once you missed it")
    func lastNight() async throws {
        let defaults = try #require(UserDefaults(suiteName: "feed.lastNight"))
        defaults.removePersistentDomain(forName: "feed.lastNight")
        let reader = loadedReader()
        let shows = FeedFixtures.items(now: Self.now).map(\.event)
        reader.unlogged = [shows[0], shows[1]]
        let model = FeedViewModel(reader: reader, activity: StubActivityReader(), defaults: defaults, now: { Self.now })
        await model.load()
        #expect(model.lastNight == shows[0])
        // Not during the show, and not about something weeks ago.
        #expect(reader.askedRange == Self.now.addingTimeInterval(-7 * 86_400)..<Self.now.addingTimeInterval(-3 * 3_600))

        model.missLastNight()
        #expect(model.lastNight == nil)
        await model.refresh()
        #expect(model.lastNight == shows[1])
    }

    @Test("refresh calls the reader again and replaces the items")
    func refreshReplaces() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.feed = .success([Self.items[1]])
        await model.refresh()
        #expect(reader.feedCalls == 2)
        #expect(model.items == [Self.items[1]])
    }

    @Test("a refresh failure keeps the items and shows the toast")
    func refreshFailureKeepsItems() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.feed = .failure(StubFeedReader.StubError())
        await model.refresh()
        #expect(model.state == .loaded)
        #expect(model.items.count == 3)
        #expect(model.toast?.message == "We couldn't refresh Feed.")
    }

    @Test("retry after a failure loads")
    func retryAfterFailure() async {
        let reader = loadedReader()
        reader.feed = .failure(StubFeedReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
        reader.feed = .success(Self.items)
        await model.retry()
        #expect(model.state == .loaded)
        #expect(model.items.count == 3)
    }

    @Test("a second load while the first is running does not fetch again")
    func loadingGuard() async {
        let reader = loadedReader()
        reader.gated = true
        let model = makeModel(reader)
        let first = Task { await model.load() }
        while reader.feedCalls == 0 { await Task.yield() }
        await model.load()
        #expect(reader.feedCalls == 1)
        reader.release()
        await first.value
        #expect(model.state == .loaded)
    }

    @Test("paging keeps separate logs for the same show and removes overlap by wristband ID")
    func pagingAndRefresh() async throws {
        let reader = loadedReader()
        let model = makeModel(reader)
        let sample = try #require(Self.items.first)
        let posts = (0..<51).map { index in
            FeedPost.community(FeedItem(id: UUID(), ownerID: UUID(), ownerDisplayName: nil, ownerUsername: nil,
                     score: 8, note: nil, createdAt: Self.now.addingTimeInterval(-Double(index)), event: sample.event))
        }
        let boundary = try #require(posts.prefix(50).last)
        let cursor = FeedCursor(timestamp: "2026-11-18T15:29:11.123456+00:00", id: boundary.id)
        reader.next = cursor
        reader.feed = .success(Array(posts.prefix(50)))
        await model.load()
        #expect(model.hasMore)
        reader.feed = .failure(StubFeedReader.StubError())
        await model.loadMore()
        #expect(model.items == Array(posts.prefix(50)))
        #expect(model.toast != nil)
        reader.next = nil
        reader.feed = .success(Array(posts.suffix(2)))
        await model.loadMore()
        #expect(model.items == posts)
        #expect(!model.hasMore)
        await model.loadMore()
        reader.feed = .success([sample])
        await model.refresh()
        #expect(model.items == [sample])
        #expect(reader.cursors == [nil, cursor, cursor, nil])
    }

    @Test("removing an earlier row keeps the next older post reachable")
    func deletedPostDoesNotShiftThePageBoundary() async throws {
        let reader = loadedReader()
        let model = makeModel(reader)
        var posts = Self.items
        let boundary = try #require(posts.prefix(2).last)
        let cursor = FeedCursor(timestamp: "2026-11-17T13:30:00.123456+00:00", id: boundary.id)
        reader.feed = .success(Array(posts.prefix(2)))
        reader.next = cursor
        await model.load()

        posts.removeFirst()
        reader.feed = .success(Array(posts.drop(while: { $0.id != cursor.id }).dropFirst()))
        reader.next = nil
        await model.loadMore()
        #expect(reader.cursors == [nil, cursor])
        #expect(model.items == Self.items)
        #expect(!model.hasMore)
    }

    @Test("the feed asks the reader for at most 50 items")
    func feedLimit() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        await model.refresh()
        #expect(reader.feedLimits == [50, 50])
    }

    @Test("a refresh that fails before any content loaded goes to .failed, not a toast")
    func refreshBeforeContentFails() async {
        let reader = loadedReader()
        reader.feed = .failure(StubFeedReader.StubError())
        let model = makeModel(reader)
        await model.refresh()
        #expect(model.state == .failed)
        #expect(model.toast == nil)
    }

    private static let eventA = Event(id: UUID(), name: "A", venueName: "V", venueCity: "C", startsAt: now, year: 2026, source: "t", sourceId: "a")
    private static let eventB = Event(id: UUID(), name: "B", venueName: "V", venueCity: "C", startsAt: now, year: 2026, source: "t", sourceId: "b")

    @Test("openEvent with log pushes the event and flags the sheet")
    func openEventWithLog() {
        let model = makeModel(StubFeedReader())
        model.openEvent(Self.eventA, log: true)
        #expect(model.pushedEvent == Self.eventA)
        #expect(model.logOnOpen)
    }

    @Test("a plain openEvent after a popped log open does not flag the sheet")
    func plainOpenAfterPop() {
        let model = makeModel(StubFeedReader())
        model.openEvent(Self.eventA, log: true)
        model.pushedEvent = nil
        model.openEvent(Self.eventB)
        #expect(model.pushedEvent == Self.eventB)
        #expect(!model.logOnOpen)
    }

    @Test("openEvent is ignored while an event is already pushed")
    func secondOpenIgnored() {
        let model = makeModel(StubFeedReader())
        model.openEvent(Self.eventA, log: true)
        model.openEvent(Self.eventB)
        #expect(model.pushedEvent == Self.eventA)
        #expect(model.logOnOpen)
    }

    // MARK: - F7-05: Friend profile

    private static let friend = FriendRef(id: UUID(), displayName: "Maya Chen", username: "maya")

    @Test("hasPushedScreen is true for each pushed screen and false after the pop (#82)")
    func hasPushedScreenTracksPushes() {
        let model = makeModel(StubFeedReader())
        #expect(!model.hasPushedScreen)
        model.openFriend(Self.friend)
        #expect(model.hasPushedScreen)
        model.pushedFriend = nil
        #expect(!model.hasPushedScreen)
        model.openActivity()
        #expect(model.hasPushedScreen)
        model.isActivityPresented = false
        model.openEvent(Self.eventA)
        #expect(model.hasPushedScreen)
        model.pushedEvent = nil
        #expect(!model.hasPushedScreen)
    }

    @Test("openFriend pushes the friend")
    func openFriendPushes() {
        let model = makeModel(StubFeedReader())
        model.openFriend(Self.friend)
        #expect(model.pushedFriend == Self.friend)
    }

    @Test("openFriend is ignored while an event, Activity or friend is pushed")
    func openFriendGuards() {
        let withEvent = makeModel(StubFeedReader())
        withEvent.openEvent(Self.eventA)
        withEvent.openFriend(Self.friend)
        #expect(withEvent.pushedFriend == nil)

        let withActivity = makeModel(StubFeedReader())
        withActivity.openActivity()
        withActivity.openFriend(Self.friend)
        #expect(withActivity.pushedFriend == nil)

        let withFriend = makeModel(StubFeedReader())
        withFriend.openFriend(Self.friend)
        withFriend.openFriend(FriendRef(id: UUID(), displayName: nil, username: "dev"))
        #expect(withFriend.pushedFriend == Self.friend)
    }

    @Test("openEvent and openActivity are ignored while a friend is pushed")
    func eventAndActivityIgnoredUnderFriend() {
        let model = makeModel(StubFeedReader())
        model.openFriend(Self.friend)
        model.openEvent(Self.eventA)
        model.openActivity()
        #expect(model.pushedEvent == nil)
        #expect(!model.isActivityPresented)
    }

    @Test("openEvent is ignored while Activity is presented")
    func openEventIgnoredUnderActivity() {
        let model = makeModel(StubFeedReader())
        model.openActivity()
        model.openEvent(Self.eventA, log: true)
        #expect(model.pushedEvent == nil)
        #expect(!model.logOnOpen)
        #expect(model.isActivityPresented)
    }

    // MARK: - F7-04: Activity bell

    @Test("unread count above zero lights the bell dot")
    func unreadLightsDot() async {
        let unread = StubActivityReader()
        unread.unread = .success(2)
        let model = makeModel(loadedReader(), unread: unread)
        await model.load()
        #expect(model.hasUnreadActivity)
    }

    @Test("zero unread leaves the dot off")
    func zeroUnreadNoDot() async {
        let model = makeModel(loadedReader(), unread: StubActivityReader())
        await model.load()
        #expect(!model.hasUnreadActivity)
    }

    @Test("an unread count failure means no dot and the feed still loads")
    func unreadFailureIsolated() async {
        let unread = StubActivityReader()
        unread.unread = .failure(StubActivityReader.StubError())
        let model = makeModel(loadedReader(), unread: unread)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
        #expect(!model.hasUnreadActivity)
    }

    @Test("openActivity clears the dot and presents Activity")
    func openActivityClearsDot() async {
        let unread = StubActivityReader()
        unread.unread = .success(1)
        let model = makeModel(loadedReader(), unread: unread)
        await model.load()
        model.openActivity()
        #expect(!model.hasUnreadActivity)
        #expect(model.isActivityPresented)
    }

    @Test("an unread fetch that resolves after openActivity can't bring the dot back")
    func staleUnreadIgnored() async {
        let unread = StubActivityReader()
        unread.unread = .success(3)
        unread.gatesUnread = true
        let model = makeModel(loadedReader(), unread: unread)
        let loading = Task { await model.load() }
        while !unread.isWaiting { await Task.yield() }
        model.openActivity()
        unread.release()
        await loading.value
        #expect(!model.hasUnreadActivity)
        // The next refresh shows the server's truth.
        unread.gatesUnread = false
        await model.refresh()
        #expect(model.hasUnreadActivity)
    }

    @Test("openActivity is ignored while an event is pushed")
    func openActivityIgnoredWithEvent() {
        let model = makeModel(loadedReader(), unread: StubActivityReader())
        model.openEvent(Self.items[0].event)
        model.openActivity()
        #expect(!model.isActivityPresented)
    }
}

extension FeedViewModelTests {
    @Test("a second load after success keeps the content when the reader now fails (#82)")
    func reappearWhileOfflineKeepsContent() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.feed = .failure(StubFeedReader.StubError())
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items.count == 3)
        #expect(model.toast == nil)
    }
}
