//
//  ActivityViewModel.swift
//  wristband
//
//  State for Activity (F7-04). Load / refresh / retry follow `FeedViewModel`. After a
//  successful load the loaded unread rows are marked read on the server (best effort);
//  their dots stay on screen for this visit.
//

import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class ActivityViewModel {

    enum LoadState: Equatable { case loading, loaded, failed }

    static let pageLimit = 100
    static let bannerDismissedKey = "activity.notificationsBannerDismissed"

    private(set) var state: LoadState = .loading
    private(set) var items: [ActivityItem] = []
    private(set) var showsPermissionBanner = false
    var toast: WBToastContent?

    private let reader: any ActivityReader
    private let permission: any NotificationPermissionChecking
    private let defaults: UserDefaults
    private let now: () -> Date
    let calendar: Calendar
    private var isLoading = false
    private var answering: Set<UUID> = []

    private static let logger = Logger(subsystem: "com.wristband.wristband", category: "activity")

    init(
        reader: (any ActivityReader)? = nil,
        permission: (any NotificationPermissionChecking)? = nil,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.reader = reader ?? SupabaseActivityReader.live
        self.permission = permission ?? SystemNotificationPermission()
        self.defaults = defaults
        self.now = now
        self.calendar = calendar
    }

    var currentDate: Date { now() }

    var sections: [(section: ActivitySection, items: [ActivityItem])] {
        ActivitySection.group(items, now: now(), calendar: calendar)
    }

    /// First load. Does nothing once content is showing: `.task` re-runs on every reappear, and
    /// `refresh()` is the path that keeps content on failure.
    func load() async {
        guard state != .loaded, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if await fetch() {
            state = .loaded
            await markLoadedUnreadRead()
        } else {
            state = .failed
        }
    }

    /// Keeps what is on screen. A failure toasts when content is showing, else shows the error state.
    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if await fetch() {
            state = .loaded
            await markLoadedUnreadRead()
        } else if state == .loaded {
            toast = WBToastContent(message: "We couldn't refresh your activity.", variant: .error)
        } else {
            state = .failed
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// First appearance: the permission check runs alongside the load so the banner doesn't pop in after the list.
    func start() async {
        async let permissionLoaded: Void = loadPermission()
        await load()
        await permissionLoaded
    }

    func loadPermission() async {
        let denied = await permission.isDenied()
        showsPermissionBanner = denied && !defaults.bool(forKey: Self.bannerDismissedKey)
    }

    func dismissBanner() {
        defaults.set(true, forKey: Self.bannerDismissedKey)
        showsPermissionBanner = false
    }

    func answer(_ item: ActivityItem, accept: Bool) async {
        guard let invite = item.invite, answering.insert(item.id).inserted else { return }
        defer { answering.remove(item.id) }
        do {
            try await reader.answerInvite(wristbandID: invite.wristbandID, accept: accept)
            if accept {
                if let index = items.firstIndex(where: { $0.id == item.id }) { items[index].invite?.accepted = true }
                toast = WBToastContent(message: "You now show on \(item.actorName)'s wristband.", variant: .success)
            } else {
                items.removeAll { $0.id == item.id }
                toast = WBToastContent(message: "You won't show on \(item.actorName)'s wristband.", variant: .success)
            }
        } catch {
            Self.logger.error("Invite answer failed: \(error.localizedDescription)")
            toast = WBToastContent(message: "We couldn't send your answer.", variant: .error)
        }
    }

    private func fetch() async -> Bool {
        do {
            items = try await reader.recent(limit: Self.pageLimit)
            return true
        } catch {
            Self.logger.error("Activity failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Unread ids, plus everything older than the page when the page is full. Failures are only logged.
    private func markLoadedUnreadRead() async {
        let ids = items.filter(\.isUnread).map(\.id)
        let olderThan = items.count == Self.pageLimit ? items.last?.createdAt : nil
        guard !ids.isEmpty || olderThan != nil else { return }
        do {
            try await reader.markRead(ids: ids, olderThan: olderThan)
        } catch {
            Self.logger.error("Mark read failed: \(error.localizedDescription)")
        }
    }
}
