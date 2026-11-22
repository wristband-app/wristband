//
//  FriendProfileViewModel.swift
//  wristband
//
//  State for Friend profile (F7-05). Load / refresh / retry follow `ProfileViewModel`:
//  first load moves `.loading` to `.loaded`, `.failed` or `.notFound`; a refresh keeps what
//  is on screen and toasts when it fails. Stats and "in common" are derived on change.
//

import Foundation
import Observation

@MainActor
@Observable
final class FriendProfileViewModel {

    enum LoadState: Equatable { case loading, loaded, failed, notFound }

    private enum FetchResult { case loaded, failed, notFound }

    let friend: FriendRef
    private(set) var state: LoadState = .loading
    private(set) var header: FriendHeader
    /// Theirs: only the wristbands you are allowed to see.
    private(set) var wristbands: [ProfileWristband] = [] {
        didSet { derive() }
    }
    private(set) var myWristbands: [ProfileWristband] = [] {
        didSet { derive() }
    }
    private(set) var common: [CommonShow] = []
    private(set) var stats = FriendInsights.stats(theirs: [], commonCount: 0)
    var toast: WBToastContent?
    /// You blocked this person in this session. Their profile then reads as not found (RLS),
    /// so the view shows a "You blocked …" state with Unblock instead.
    private(set) var isBlocked = false
    private(set) var isUpdatingBlock = false

    private let reader: any FriendProfileReader
    private let safety: any SafetyClient
    private var isLoading = false

    init(friend: FriendRef, reader: (any FriendProfileReader)? = nil, safety: (any SafetyClient)? = nil) {
        self.friend = friend
        self.header = FriendHeader(ref: friend)
        self.reader = reader ?? SupabaseFriendProfileReader.live
        self.safety = safety ?? SupabaseSafetyClient.live
    }

    /// "@maya", else their name: how menus and confirmations refer to this person.
    var label: String { header.handle ?? header.name }

    /// Blocks, then reloads (the profile disappears under RLS). Returns whether it worked.
    @discardableResult
    func block() async -> Bool {
        guard !isUpdatingBlock else { return false }
        isUpdatingBlock = true
        defer { isUpdatingBlock = false }
        do {
            try await safety.block(friend.id)
            markBlocked()
            return true
        } catch {
            toast = WBToastContent(message: "Couldn't block \(label). Try again.", variant: .error)
            return false
        }
    }

    /// Called after a report that also blocked them.
    func markBlocked() {
        isBlocked = true
        wristbands = []
        state = .notFound
        toast = WBToastContent(message: "Blocked \(label). You can unblock them in Settings.", variant: .success)
    }

    func unblock() async {
        guard !isUpdatingBlock else { return }
        isUpdatingBlock = true
        defer { isUpdatingBlock = false }
        do {
            try await safety.unblock(friend.id)
            isBlocked = false
            state = .loading
            await load()
        } catch {
            toast = WBToastContent(message: "Couldn't unblock \(label). Try again.", variant: .error)
        }
    }

    /// First load. Does nothing once content is showing: `.task` re-runs on every reappear, and
    /// `refresh()` is the path that keeps content on failure.
    func load() async {
        guard state == .loading || state == .failed, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        switch await fetch() {
        case .loaded: state = .loaded
        case .failed: state = .failed
        case .notFound: state = .notFound
        }
    }

    /// Keeps what is on screen. A failure toasts when content is showing, else shows the error state.
    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        switch await fetch() {
        case .loaded:
            state = .loaded
        case .notFound:
            state = .notFound
        case .failed:
            if state == .loaded {
                toast = WBToastContent(message: "We couldn't refresh this profile.", variant: .error)
            } else {
                state = .failed
            }
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    private func fetch() async -> FetchResult {
        let id = friend.id
        async let profile = reader.profile(of: id)
        async let theirs = reader.wristbands(of: id)
        async let mine = reader.myWristbands()
        do {
            let (newProfile, newTheirs, newMine) = try await (profile, theirs, mine)
            guard let newProfile else { return .notFound }
            header = newProfile
            myWristbands = newMine
            wristbands = newTheirs
            return .loaded
        } catch {
            return .failed
        }
    }

    private func derive() {
        common = FriendInsights.common(mine: myWristbands, theirs: wristbands)
        stats = FriendInsights.stats(theirs: wristbands, commonCount: common.count)
    }
}
