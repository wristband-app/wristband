//
//  AccountDataResetTests.swift
//  wristbandTests
//
//  F10-05a: local per-account cleanup after a successful account deletion.
//

import Testing
import Foundation
@testable import wristband

@MainActor
private final class StubQueue: PendingWristbandQueueClearing {
    private(set) var discarded: [UUID] = []
    func discardAll(for userID: UUID) { discarded.append(userID) }
}

@MainActor
@Suite("AccountDataReset")
struct AccountDataResetTests {

    private func isolatedDefaults() -> UserDefaults {
        let name = "AccountDataResetTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func privateCache() -> URLCache { URLCache(memoryCapacity: 1_000_000, diskCapacity: 0) }

    @Test("clears cached avatar responses")
    func clearsURLCache() {
        let cache = privateCache()
        let request = URLRequest(url: URL(string: "https://proj.supabase.co/storage/v1/object/public/avatars/a/1.jpg")!)
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        cache.storeCachedResponse(CachedURLResponse(response: response, data: Data([1, 2, 3])), for: request)
        #expect(cache.cachedResponse(for: request) != nil)

        AccountDataReset(defaults: isolatedDefaults(), urlCache: cache).run(for: UUID())

        #expect(cache.cachedResponse(for: request) == nil)
    }

    @Test("removes both keys, leaves others, clears the queue")
    func resetsEverything() {
        let defaults = isolatedDefaults()
        defaults.set(["a"], forKey: RecentSearchesStore.defaultsKey)
        defaults.set(["b"], forKey: RecentSearchesStore.mapDefaultsKey)
        defaults.set(true, forKey: ActivityViewModel.bannerDismissedKey)
        defaults.set("keep", forKey: "other")
        let userID = UUID()
        OnboardingProgressStore(defaults: defaults).begin(for: userID)
        ChecklistStore(defaults: defaults).save(Checklist(startedAt: .now, offered: []), for: userID)
        let queue = StubQueue()

        AccountDataReset(defaults: defaults, pendingQueue: queue, urlCache: privateCache()).run(for: userID)

        #expect(defaults.object(forKey: RecentSearchesStore.defaultsKey) == nil)
        #expect(defaults.object(forKey: RecentSearchesStore.mapDefaultsKey) == nil)
        #expect(defaults.object(forKey: ActivityViewModel.bannerDismissedKey) == nil)
        #expect(defaults.string(forKey: "other") == "keep")
        #expect(OnboardingProgressStore(defaults: defaults).pendingStep(for: userID) == nil)
        #expect(ChecklistStore(defaults: defaults).load(for: userID) == nil)
        #expect(queue.discarded == [userID])
    }

    @Test("nil queue is fine")
    func nilCollaborators() {
        AccountDataReset(defaults: isolatedDefaults(), urlCache: privateCache()).run(for: UUID())
    }
}
