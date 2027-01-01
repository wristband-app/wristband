//
//  ActivityViewModelTests.swift
//  wristbandTests
//
//  F7-04: load / refresh / retry, mark-read rules and the notifications-off banner.
//

import Testing
import Foundation
@testable import wristband

/// Canned `ActivityReader` with result switches and call recording.
final class StubActivityReader: ActivityReader, @unchecked Sendable {
    struct StubError: Error {}

    var recentResult: Result<[ActivityItem], Error> = .success([])
    var unread: Result<Int, Error> = .success(0)
    var markReadResult: Result<Void, Error> = .success(())
    /// When set, `unreadCount` waits for `release()` before returning.
    var gatesUnread = false
    private(set) var recentLimits: [Int] = []
    private(set) var markReadCalls: [(ids: [UUID], olderThan: Date?)] = []
    private var continuation: CheckedContinuation<Void, Never>?
    var isWaiting: Bool { continuation != nil }

    func recent(limit: Int) async throws -> [ActivityItem] {
        recentLimits.append(limit)
        return try recentResult.get()
    }

    func unreadCount() async throws -> Int {
        let result = unread
        if gatesUnread { await withCheckedContinuation { continuation = $0 } }
        return try result.get()
    }

    func markRead(ids: [UUID], olderThan: Date?) async throws {
        markReadCalls.append((ids, olderThan))
        try markReadResult.get()
    }

    var answerResult: Result<Void, Error> = .success(())
    private(set) var answers: [Bool] = []

    func answerInvite(wristbandID: UUID, accept: Bool) async throws {
        answers.append(accept)
        try answerResult.get()
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }
}

struct StubPermission: NotificationPermissionChecking {
    var denied: Bool
    func isDenied() async -> Bool { denied }
}

private final class MutablePermission: NotificationPermissionChecking, @unchecked Sendable {
    private let lock = NSLock()
    private var value: Bool
    init(denied: Bool) { value = denied }
    func set(denied: Bool) { lock.withLock { value = denied } }
    func isDenied() async -> Bool { lock.withLock { value } }
}

@MainActor
@Suite("ActivityViewModel")
struct ActivityViewModelTests {

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let now = ISO8601DateFormatter().date(from: "2026-11-18T15:30:00Z")!
    private static let items = ActivityFixtures.items(now: now) // two unread, two read

    private func makeDefaults() -> UserDefaults {
        let suite = "activity-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeModel(
        _ reader: StubActivityReader, denied: Bool = false, defaults: UserDefaults? = nil
    ) -> ActivityViewModel {
        ActivityViewModel(
            reader: reader, permission: StubPermission(denied: denied), defaults: defaults ?? makeDefaults(),
            now: { Self.now }, calendar: Self.utc
        )
    }

    @Test("loadPermission re-evaluates after the status changes (foreground re-check)")
    func loadPermissionReevaluates() async {
        let permission = MutablePermission(denied: true)
        let model = ActivityViewModel(
            reader: loadedReader(), permission: permission, defaults: makeDefaults(),
            now: { Self.now }, calendar: Self.utc
        )
        await model.loadPermission()
        #expect(model.showsPermissionBanner)
        permission.set(denied: false)
        await model.loadPermission()
        #expect(!model.showsPermissionBanner)
        permission.set(denied: true)
        await model.loadPermission()
        #expect(model.showsPermissionBanner)
    }

    private func loadedReader(_ items: [ActivityItem]? = nil) -> StubActivityReader {
        let reader = StubActivityReader()
        reader.recentResult = .success(items ?? Self.items)
        return reader
    }

    @Test("load success: items in reader order, limit 100, dots kept as loaded")
    func loadSuccess() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        #expect(model.state == .loading)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
        #expect(reader.recentLimits == [100])
        #expect(model.items.filter(\.isUnread).count == 2)
        #expect(model.sections.map(\.section) == [.today, .thisWeek, .earlier])
    }

    @Test("markRead gets only the unread ids, with no cutoff on a short page")
    func marksOnlyUnread() async {
        let reader = loadedReader()
        await makeModel(reader).load()
        #expect(reader.markReadCalls.count == 1)
        #expect(Set(reader.markReadCalls[0].ids) == Set(Self.items.filter(\.isUnread).map(\.id)))
        #expect(reader.markReadCalls[0].olderThan == nil)
    }

    @Test("markRead isn't called when everything is read or the list is empty")
    func noMarkReadWhenNothingUnread() async {
        let allRead = Self.items.map {
            ActivityItem(id: $0.id, kind: $0.kind, actorID: $0.actorID, actorDisplayName: $0.actorDisplayName,
                         actorUsername: $0.actorUsername, createdAt: $0.createdAt, isUnread: false, event: $0.event, score: $0.score)
        }
        let readReader = loadedReader(allRead)
        await makeModel(readReader).load()
        let emptyReader = loadedReader([])
        let emptyModel = makeModel(emptyReader)
        await emptyModel.load()
        #expect(readReader.markReadCalls.isEmpty)
        #expect(emptyReader.markReadCalls.isEmpty)
        #expect(emptyModel.state == .loaded)
    }

    @Test("olderThan is the oldest createdAt, only when the page is full")
    func olderThanOnFullPage() async {
        let full = (0..<100).map { index in
            ActivityItem(id: UUID(), kind: .follow, actorID: UUID(), actorDisplayName: "A", actorUsername: nil,
                         createdAt: Self.now.addingTimeInterval(-Double(index) * 60), isUnread: index == 0, event: nil, score: nil)
        }
        let reader = loadedReader(full)
        await makeModel(reader).load()
        #expect(reader.markReadCalls.count == 1)
        #expect(reader.markReadCalls[0].olderThan == full.last?.createdAt)
    }

    @Test("a full page with every loaded row read still marks older unread rows")
    func fullPageAllReadStillMarksOlder() async {
        let full = (0..<100).map { index in
            ActivityItem(id: UUID(), kind: .follow, actorID: UUID(), actorDisplayName: "A", actorUsername: nil,
                         createdAt: Self.now.addingTimeInterval(-Double(index) * 60), isUnread: false, event: nil, score: nil)
        }
        let reader = loadedReader(full)
        await makeModel(reader).load()
        #expect(reader.markReadCalls.count == 1)
        #expect(reader.markReadCalls[0].ids.isEmpty)
        #expect(reader.markReadCalls[0].olderThan == full.last?.createdAt)
    }

    @Test("a successful refresh marks the loaded unread rows read")
    func refreshMarksRead() async {
        let reader = loadedReader([])
        let model = makeModel(reader)
        await model.load()
        #expect(reader.markReadCalls.isEmpty)
        reader.recentResult = .success(Self.items)
        await model.refresh()
        #expect(reader.markReadCalls.count == 1)
        #expect(Set(reader.markReadCalls[0].ids) == Set(Self.items.filter(\.isUnread).map(\.id)))
    }

    @Test("markRead isn't called when the load fails")
    func noMarkReadOnFailure() async {
        let reader = StubActivityReader()
        reader.recentResult = .failure(StubActivityReader.StubError())
        await makeModel(reader).load()
        #expect(reader.markReadCalls.isEmpty)
    }

    @Test("a markRead failure keeps the loaded state and items")
    func markReadFailureIgnored() async {
        let reader = loadedReader()
        reader.markReadResult = .failure(StubActivityReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
        #expect(model.toast == nil)
    }

    @Test("load failure shows the error state; retry recovers")
    func failureThenRetry() async {
        let reader = StubActivityReader()
        reader.recentResult = .failure(StubActivityReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
        reader.recentResult = .success(Self.items)
        await model.retry()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
    }

    @Test("refresh failure while loaded toasts and keeps the items")
    func refreshFailureToasts() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.recentResult = .failure(StubActivityReader.StubError())
        await model.refresh()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
        #expect(model.toast?.message == "We couldn't refresh your activity.")
    }

    @Test("refresh failure before anything loaded shows the error state")
    func refreshFailureWhileFailed() async {
        let reader = StubActivityReader()
        reader.recentResult = .failure(StubActivityReader.StubError())
        let model = makeModel(reader)
        await model.refresh()
        #expect(model.state == .failed)
        #expect(model.toast == nil)
    }

    // MARK: Banner

    @Test("banner shows when denied and not dismissed")
    func bannerShownWhenDenied() async {
        let model = makeModel(loadedReader(), denied: true)
        await model.loadPermission()
        #expect(model.showsPermissionBanner)
    }

    @Test("banner stays hidden when notifications aren't denied")
    func bannerHiddenWhenNotDenied() async {
        let model = makeModel(loadedReader(), denied: false)
        await model.loadPermission()
        #expect(!model.showsPermissionBanner)
    }

    @Test("dismissing hides the banner and persists across view models")
    func dismissPersists() async {
        let defaults = makeDefaults()
        let model = makeModel(loadedReader(), denied: true, defaults: defaults)
        await model.loadPermission()
        model.dismissBanner()
        #expect(!model.showsPermissionBanner)
        let next = makeModel(loadedReader(), denied: true, defaults: defaults)
        await next.loadPermission()
        #expect(!next.showsPermissionBanner)
    }
}

extension ActivityViewModelTests {
    @Test("a second load after success keeps the content when the reader now fails (#82)")
    func reappearWhileOfflineKeepsContent() async {
        let reader = StubActivityReader()
        reader.recentResult = .success(Self.items)
        let model = makeModel(reader)
        await model.load()
        reader.recentResult = .failure(StubActivityReader.StubError())
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.items == Self.items)
    }

    @Test("start: the permission banner is ready before the list finishes loading")
    func bannerIsReadyBeforeListLoads() async {
        final class Probe: ActivityReader, @unchecked Sendable {
            var onRecent: (@Sendable () async -> Void)?
            func recent(limit: Int) async throws -> [ActivityItem] {
                try? await Task.sleep(for: .milliseconds(100))
                await onRecent?()
                return []
            }
            func unreadCount() async throws -> Int { 0 }
            func markRead(ids: [UUID], olderThan: Date?) async throws {}
            func answerInvite(wristbandID: UUID, accept: Bool) async throws {}
        }
        let probe = Probe()
        let model = ActivityViewModel(
            reader: probe, permission: StubPermission(denied: true), defaults: makeDefaults(),
            now: { Self.now }, calendar: Self.utc
        )
        final class Seen: @unchecked Sendable { var banner: Bool? }
        let seen = Seen()
        probe.onRecent = { await MainActor.run { seen.banner = model.showsPermissionBanner } }
        await model.start()
        #expect(seen.banner == true)
        #expect(model.state == .loaded)
    }
}

@MainActor
@Suite("Show invites")
struct ShowInviteTests {
    private func loaded(_ reader: StubActivityReader) async -> ActivityViewModel {
        reader.recentResult = .success([ActivityFixtures.invite()])
        let model = ActivityViewModel(reader: reader, permission: StubPermission(denied: false))
        await model.load()
        return model
    }

    @Test("accepting keeps the row as accepted, declining removes it")
    func answers() async throws {
        let reader = StubActivityReader()
        let model = await loaded(reader)
        await model.answer(try #require(model.items.first), accept: true)
        #expect(model.items.first?.invite?.accepted == true)
        await model.answer(try #require(model.items.first), accept: false)
        #expect(model.items.isEmpty)
        #expect(reader.answers == [true, false])
    }

    @Test("a failed answer changes nothing and says so")
    func failure() async throws {
        let reader = StubActivityReader()
        reader.answerResult = .failure(StubActivityReader.StubError())
        let model = await loaded(reader)
        await model.answer(try #require(model.items.first), accept: true)
        #expect(model.items.first?.invite?.accepted == false)
        #expect(model.toast?.variant == .error)
    }
}
