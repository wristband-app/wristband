//
//  FriendsStore.swift
//  wristband
//
//  App-wide follow graph (F7-01). Owned by RootView so it resets on sign-out.
//  Lazy: no network until a FollowButton appears.
//

import Foundation
import Observation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "FriendsStore")

// MARK: - FollowState

enum FollowState: Equatable, Sendable {
    case follow, following, followBack

    var title: String {
        switch self {
        case .follow:     "Follow"
        case .following:  "Following"
        case .followBack: "Follow back"
        }
    }

    var tint: WBPillButtonStyle.Tint {
        self == .following ? .fill : .ink
    }
}

// MARK: - FriendsStore

@MainActor @Observable
final class FriendsStore {

    enum LoadState: Equatable { case idle, loading, loaded, failed }

    private(set) var loadState: LoadState = .idle
    private(set) var following: Set<UUID> = []
    private(set) var followers: Set<UUID> = []
    private(set) var inFlightIDs: Set<UUID> = []
    var toast: WBToastContent?

    @ObservationIgnored private let reader: any FollowsReader
    @ObservationIgnored private let writer: any FollowWriter
    @ObservationIgnored private let currentUserIDProvider: @MainActor @Sendable () -> UUID?
    /// Users toggled while a load was running; their local value wins over the server's.
    @ObservationIgnored private var touchedDuringLoad: Set<UUID> = []

    init(
        reader: (any FollowsReader)? = nil,
        writer: (any FollowWriter)? = nil,
        currentUserID: @escaping @MainActor @Sendable () -> UUID? = {
            SupabaseClientProvider.shared?.auth.currentUser?.id
        }
    ) {
        self.reader = reader ?? SupabaseFollowsClient.live
        self.writer = writer ?? SupabaseFollowsClient.live
        self.currentUserIDProvider = currentUserID
    }

    /// Read once from the provider (the store lives for one session), so FollowButton redraws don't hit auth.
    @ObservationIgnored private var cachedUserID: UUID?
    var currentUserID: UUID? {
        if cachedUserID == nil { cachedUserID = currentUserIDProvider() }
        return cachedUserID
    }

    func state(for userID: UUID) -> FollowState {
        if following.contains(userID) { return .following }
        return followers.contains(userID) ? .followBack : .follow
    }

    func loadIfNeeded() async {
        guard loadState == .idle || loadState == .failed else { return }
        await reload()
    }

    func reload() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let graph = try await reader.myFollowGraph()
            let pinned = inFlightIDs.union(touchedDuringLoad)
            following = graph.following.subtracting(pinned).union(following.intersection(pinned))
            followers = graph.followers
            loadState = .loaded
        } catch {
            logger.error("FollowsReader.myFollowGraph failed: \(error)")
            loadState = .failed
        }
        touchedDuringLoad.removeAll()
    }

    func toggle(_ userID: UUID) async {
        guard userID != currentUserID, !inFlightIDs.contains(userID) else { return }

        let wasFollowing = following.contains(userID)
        if wasFollowing { following.remove(userID) } else { following.insert(userID) }
        inFlightIDs.insert(userID)
        if loadState == .loading { touchedDuringLoad.insert(userID) }
        defer { inFlightIDs.remove(userID) }

        do {
            try await writer.setFollowing(userID, !wasFollowing)
        } catch {
            logger.error("FollowWriter.setFollowing failed: \(error)")
            if wasFollowing { following.insert(userID) } else { following.remove(userID) }
            // Rolled back: a concurrent reload's server value should win, not this stale local one.
            touchedDuringLoad.remove(userID)
            toast = WBToastContent(
                message: wasFollowing ? "Couldn't unfollow. Try again." : "Couldn't follow. Try again.",
                variant: .error
            )
        }
    }
}
