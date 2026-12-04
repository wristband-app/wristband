//
//  AccountDataReset.swift
//  wristband
//
//  Clears per-account local data after a successful account deletion (F10-05a):
//  the offline wristband queue, recent searches (Feed and Explore map), the Activity banner flag and
//  the shell's tab state and the onboarding pending-step flag.
//

import Foundation

@MainActor
struct AccountDataReset {

    var defaults: UserDefaults = .standard
    var pendingQueue: (any PendingWristbandQueueClearing)?
    var urlCache: URLCache = .shared

    func run(for userID: UUID) {
        defaults.removeObject(forKey: RecentSearchesStore.defaultsKey)
        defaults.removeObject(forKey: RecentSearchesStore.mapDefaultsKey)
        defaults.removeObject(forKey: ActivityViewModel.bannerDismissedKey)
        OnboardingProgressStore(defaults: defaults).finish(for: userID)
        urlCache.removeAllCachedResponses()
        pendingQueue?.discardAll(for: userID)
    }
}
