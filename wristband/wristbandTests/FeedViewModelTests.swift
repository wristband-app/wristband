//
//  FeedViewModelTests.swift
//  wristbandTests
//
//  F7-02: load / refresh / retry, the new-account decision, carousel isolation and scope.
//

import Testing
import Foundation
@testable import wristband

/// Canned `FeedReader` with result switches, call counters and an optional gate on `friendsFeed`.
final class StubFeedReader: FeedReader, @unchecked Sendable {
    struct StubError: Error {}

    var feed: Result<[FeedItem], Error> = .success([])
    var count: Result<Int, Error> = .success(0)
    var week: Result<[Event], Error> = .success([])
    private(set) var feedCalls = 0
    private(set) var feedLimits: [Int] = []
    var city: Result<String?, Error> = .success(nil)
    /// Result for city-filtered calls; the unfiltered `week` is used when nil.
    var cityWeek: Result<[Event], Error>?
    private(set) var weekCalls: [(start: Date, days: Int, limit: Int)] = []
    private(set) var weekCities: [String?] = []
    /// When set, `friendsFeed` waits for `release()` before returning.
    var gated = false
    private var continuation: CheckedContinuation<Void, Never>?

    func friendsFeed(limit: Int) async throws -> [FeedItem] {
        feedCalls += 1
        feedLimits.append(limit)
        if gated { await withCheckedContinuation { continuation = $0 } }
        return try feed.get()
    }

    func myWristbandCount() async throws -> Int { try count.get() }

    func thisWeek(from start: Date, days: Int, limit: Int, city: String?) async throws -> [Event] {
        weekCalls.append((start, days, limit))
        weekCities.append(city)
        if city != nil, let cityWeek { return try cityWeek.get() }
        return try week.get()
    }

    func myCity() async throws -> String? { try city.get() }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
@Suite("FeedViewModel")
struct FeedViewModelTests {

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let now = ISO8601DateFormatter().date(from: "2026-11-18T15:30:00Z")!

    private static let items = FeedFixtures.items(now: now)

    private func makeModel(_ reader: StubFeedReader) -> FeedViewModel {
        FeedViewModel(reader: reader, activity: StubActivityReader(), now: { Self.now }, calendar: Self.utc)
    }

    private func makeModel(_ reader: StubFeedReader, unread: StubActivityReader) -> FeedViewModel {
        FeedViewModel(reader: reader, activity: unread, now: { Self.now }, calendar: Self.utc)
    }

    private func loadedReader() -> StubFeedReader {
        let reader = StubFeedReader()
        reader.feed = .success(Self.items)
        reader.count = .success(3)
        reader.week = .success(FeedFixtures.thisWeek())
        return reader
    }

    @Test("load success: items in reader order and the carousel set")
    func loadSuccess() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        #expect(model.state == .loading)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
        #expect(model.thisWeek == FeedFixtures.thisWeek())
    }

    @Test("city with events this week filters the carousel and titles it")
    func cityFilter() async {
        let reader = loadedReader()
        let local = [FeedFixtures.thisWeek()[0]]
        reader.city = .success("Edmonton")
        reader.cityWeek = .success(local)
        let model = makeModel(reader)
        await model.load()
        #expect(model.thisWeek == local)
        #expect(model.thisWeekTitle == "This week in Edmonton")
        #expect(reader.weekCities == ["Edmonton"])
    }

    @Test("city with no events falls back to the unfiltered carousel")
    func cityFallback() async {
        let reader = loadedReader()
        reader.city = .success("Edmonton")
        reader.cityWeek = .success([])
        let model = makeModel(reader)
        await model.load()
        #expect(model.thisWeek == FeedFixtures.thisWeek())
        #expect(model.thisWeekTitle == "This week")
        #expect(reader.weekCities == ["Edmonton", nil])
    }

    @Test("a failed city-filtered request falls back to the unfiltered carousel")
    func cityRequestFailureFallsBack() async {
        let reader = loadedReader()
        reader.city = .success("Edmonton")
        reader.cityWeek = .failure(StubFeedReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.thisWeek == FeedFixtures.thisWeek())
        #expect(model.thisWeekTitle == "This week")
    }

    @Test("no city makes one unfiltered call")
    func noCity() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        #expect(model.thisWeekTitle == "This week")
        #expect(reader.weekCities == [nil])
    }

    @Test("a failed city read counts as no city and the feed still loads")
    func cityReadFails() async {
        let reader = loadedReader()
        reader.city = .failure(StubFeedReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.thisWeek == FeedFixtures.thisWeek())
        #expect(reader.weekCities == [nil])
    }

    @Test("empty feed with no own wristbands is a new account; with wristbands it is not")
    func newAccountDecision() async {
        let reader = StubFeedReader()
        let model = makeModel(reader)
        await model.load()
        #expect(model.isNewAccount)

        reader.count = .success(3)
        await model.refresh()
        #expect(!model.isNewAccount)
        #expect(model.items.isEmpty)
    }

    @Test("a feed failure or a count failure on first load is .failed")
    func firstLoadFailure() async {
        let feedFails = loadedReader()
        feedFails.feed = .failure(StubFeedReader.StubError())
        let first = makeModel(feedFails)
        await first.load()
        #expect(first.state == .failed)
        #expect(first.items.isEmpty)

        let countFails = loadedReader()
        countFails.count = .failure(StubFeedReader.StubError())
        let second = makeModel(countFails)
        await second.load()
        #expect(second.state == .failed)
        #expect(!second.isNewAccount)
    }

    @Test("a carousel failure leaves the feed loaded and the carousel empty")
    func weekFailureIsIsolated() async {
        let reader = loadedReader()
        reader.week = .failure(StubFeedReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items.count == 3)
        #expect(model.thisWeek.isEmpty)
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

    @Test("the carousel asks for 7 days from the start of today")
    func weekWindow() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        let call = reader.weekCalls.first
        #expect(call?.start == ISO8601DateFormatter().date(from: "2026-11-18T00:00:00Z"))
        #expect(call?.days == 7)
        #expect(call?.limit == 10)
    }

    @Test("changing scope does not fetch")
    func scopeDoesNotFetch() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        model.scope = .everyone
        #expect(reader.feedCalls == 1)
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

    @Test("refresh while Everyone is selected keeps the scope and still reloads the carousel")
    func refreshInEveryoneKeepsScope() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        model.scope = .everyone
        await model.refresh()
        #expect(model.scope == .everyone)
        #expect(reader.weekCalls.count == 2)
    }

    @Test("a new account that gains a friend's wristband stops being new on refresh")
    func newAccountToLoaded() async {
        let reader = StubFeedReader()
        let model = makeModel(reader)
        await model.load()
        #expect(model.isNewAccount)
        reader.feed = .success(Self.items)
        await model.refresh()
        #expect(!model.isNewAccount)
        #expect(model.items.count == 3)
    }

    @Test("the new-account decision is false while loading and after a failure")
    func newAccountNotWhileLoadingOrFailed() async {
        let reader = StubFeedReader()
        reader.feed = .failure(StubFeedReader.StubError())
        let model = makeModel(reader)
        #expect(!model.isNewAccount)
        await model.load()
        #expect(!model.isNewAccount)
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
