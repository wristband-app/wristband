//
//  ProfileConnectionsTests.swift
//  wristbandTests
//
//  Tests for ProfileConnectionsViewModel: loading followers/following/artists, optimistic
//  artist unfollow/re-follow, and rollback on failure.
//

import Foundation
import Testing
@testable import wristband

private final class FakeConnectionsStore: ProfileConnectionsStoring, @unchecked Sendable {
    var followers: [PersonResult] = []
    var following: [PersonResult] = []
    var artists: [FollowedArtistItem] = []
    var loadFails = false
    var toggleFails = false
    private(set) var followedNames: [String] = []
    private(set) var unfollowedNames: [String] = []

    func loadFollowers(userID: UUID) async throws -> [PersonResult] {
        if loadFails { throw ProfileConnectionsError.notConfigured }
        return followers
    }

    func loadFollowing(userID: UUID) async throws -> [PersonResult] {
        if loadFails { throw ProfileConnectionsError.notConfigured }
        return following
    }

    func loadFollowedArtists(userID: UUID) async throws -> [FollowedArtistItem] {
        if loadFails { throw ProfileConnectionsError.notConfigured }
        return artists
    }

    func followArtist(userID: UUID, artistName: String) async throws {
        if toggleFails { throw ProfileConnectionsError.notConfigured }
        followedNames.append(artistName)
    }

    func unfollowArtist(userID: UUID, artistName: String) async throws {
        if toggleFails { throw ProfileConnectionsError.notConfigured }
        unfollowedNames.append(artistName)
    }
}

@MainActor
@Suite("ProfileConnectionsViewModel")
struct ProfileConnectionsTests {

    @Test("load populates followers, following and artists")
    func loadsAllThreeLists() async {
        let store = FakeConnectionsStore()
        store.followers = [PersonResult(id: UUID(), username: "maya", displayName: "Maya", avatarURL: nil, city: "Edmonton")]
        store.following = [PersonResult(id: UUID(), username: "sam", displayName: "Sam", avatarURL: nil, city: nil)]
        store.artists = [FollowedArtistItem(name: "Daniel Caesar", genres: ["r&b", "soul", "pop"])]

        let viewModel = ProfileConnectionsViewModel(userID: UUID(), initialTab: .artists, store: store)
        await viewModel.load()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.followers.count == 1)
        #expect(viewModel.following.count == 1)
        #expect(viewModel.artists.count == 1)
        #expect(viewModel.artists.first?.genreSubtitle == "r&b · soul")
    }

    @Test("toggling an artist unfollows then re-follows, and rolls back on failure")
    func toggleArtistFollowAndRollback() async {
        let store = FakeConnectionsStore()
        let artist = FollowedArtistItem(name: "Tiffany Day")
        store.artists = [artist]

        let viewModel = ProfileConnectionsViewModel(userID: UUID(), initialTab: .artists, store: store)
        await viewModel.load()
        #expect(viewModel.isFollowingArtist(artist))

        await viewModel.toggleArtistFollow(artist)
        #expect(!viewModel.isFollowingArtist(artist))
        #expect(store.unfollowedNames == ["Tiffany Day"])

        await viewModel.toggleArtistFollow(artist)
        #expect(viewModel.isFollowingArtist(artist))
        #expect(store.followedNames == ["Tiffany Day"])

        store.toggleFails = true
        await viewModel.toggleArtistFollow(artist)
        #expect(viewModel.isFollowingArtist(artist))
        #expect(viewModel.toast != nil)
    }

    @Test("load failure sets failed state")
    func loadFailure() async {
        let store = FakeConnectionsStore()
        store.loadFails = true
        let viewModel = ProfileConnectionsViewModel(userID: UUID(), initialTab: .followers, store: store)
        await viewModel.load()
        #expect(viewModel.state == .failed)
    }
}
