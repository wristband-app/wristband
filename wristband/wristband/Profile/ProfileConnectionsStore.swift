//
//  ProfileConnectionsStore.swift
//  wristband
//
//  Reads the viewer's followers, followed accounts and followed artists (with photos & genres),
//  and toggles artist follows from Profile.
//

import Foundation
import Observation
import OSLog
import Supabase

private nonisolated let logger = Logger(subsystem: "com.wristband.wristband", category: "ProfileConnections")

// MARK: - Types

enum ProfileConnectionsTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case followers
    case following
    case artists

    var id: String { rawValue }

    var title: String {
        switch self {
        case .followers: "Followers"
        case .following: "Following"
        case .artists:   "Artists"
        }
    }
}

struct FollowedArtistItem: Identifiable, Equatable, Hashable, Sendable {
    let name: String
    var imageURL: URL? = nil
    var thumbURL: URL? = nil
    var genres: [String] = []

    var id: String { name.lowercased() }
    var primaryPhotoURL: URL? { thumbURL ?? imageURL }

    var fallbackPhotoURL: URL? {
        guard let thumbURL, let imageURL, thumbURL != imageURL else { return nil }
        return imageURL
    }

    var genreSubtitle: String? {
        let labels = genres.prefix(2)
        guard !labels.isEmpty else { return nil }
        return labels.joined(separator: " · ")
    }
}

// MARK: - Store protocol

protocol ProfileConnectionsStoring: Sendable {
    func loadFollowers(userID: UUID) async throws -> [PersonResult]
    func loadFollowing(userID: UUID) async throws -> [PersonResult]
    func loadFollowedArtists(userID: UUID) async throws -> [FollowedArtistItem]
    func followArtist(userID: UUID, artistName: String) async throws
    func unfollowArtist(userID: UUID, artistName: String) async throws
}

enum ProfileConnectionsError: Error { case notConfigured }

// MARK: - Supabase implementation

struct SupabaseProfileConnectionsStore: ProfileConnectionsStoring {

    let client: SupabaseClient?

    init(client: SupabaseClient? = SupabaseClientProvider.shared) {
        self.client = client
    }

    private struct FollowRow: Decodable { let profile: ProfileRow }
    private struct ProfileRow: Decodable {
        let id: UUID
        let username: String?
        let display_name: String?
        let avatar_url: String?
        let city: String?
    }
    private struct FavouriteArtistRow: Decodable { let artist_name: String }
    private struct ArtistMetaRow: Decodable {
        let name_key: String
        let image_url: String?
        let thumb_url: String?
        let genres: [String]?
    }
    private struct NewFavouriteRow: Encodable {
        let user_id: String
        let artist_name: String
    }

    func loadFollowers(userID: UUID) async throws -> [PersonResult] {
        try await people("follower_id", where: "followee_id", is: userID)
    }

    func loadFollowing(userID: UUID) async throws -> [PersonResult] {
        try await people("followee_id", where: "follower_id", is: userID)
    }

    /// The profiles on one side of `follows`, joined on the server so no list of ids goes in the URL.
    // shortcut: the 1,000 newest, add paging when someone has more.
    private func people(_ side: String, where other: String, is userID: UUID) async throws -> [PersonResult] {
        let rows: [FollowRow] = try await requireClient().from("follows")
            .select("profile:profiles!follows_\(side)_fkey!inner(id,username,display_name,avatar_url,city)")
            .eq(other, value: userID.uuidString.lowercased())
            .order("created_at", ascending: false)
            .limit(1000)
            .execute().value
        return Self.people(from: rows.map(\.profile))
    }

    func loadFollowedArtists(userID: UUID) async throws -> [FollowedArtistItem] {
        let client = try requireClient()
        let picks: [FavouriteArtistRow] = try await client.from("favourite_artists")
            .select("artist_name")
            .eq("user_id", value: userID.uuidString.lowercased())
            .order("artist_name", ascending: true)
            .execute().value
        let names = ArtistCatalog.distinctValid(picks.map(\.artist_name))
        guard !names.isEmpty else { return [] }

        let keys = names.map { $0.lowercased() }
        let metaRows: [ArtistMetaRow] = (try? await client.from("artists")
            .select("name_key,image_url,thumb_url,genres")
            .in("name_key", values: keys)
            .execute().value) ?? []
        let metaByKey = Dictionary(uniqueKeysWithValues: metaRows.map { ($0.name_key, $0) })

        return names.map { name in
            let meta = metaByKey[name.lowercased()]
            return FollowedArtistItem(
                name: name,
                imageURL: Self.httpsURL(meta?.image_url),
                thumbURL: Self.httpsURL(meta?.thumb_url),
                genres: meta?.genres ?? []
            )
        }
    }

    func followArtist(userID: UUID, artistName: String) async throws {
        let client = try requireClient()
        try await client.from("favourite_artists")
            .upsert(
                [NewFavouriteRow(user_id: userID.uuidString.lowercased(), artist_name: artistName)],
                onConflict: "user_id,artist_name",
                ignoreDuplicates: true
            )
            .execute()
    }

    func unfollowArtist(userID: UUID, artistName: String) async throws {
        let client = try requireClient()
        try await client.from("favourite_artists")
            .delete()
            .eq("user_id", value: userID.uuidString.lowercased())
            .eq("artist_name", value: artistName)
            .execute()
    }

    func fetchProfiles(ids: [UUID], client: SupabaseClient) async throws -> [PersonResult] {
        let unique = Array(Set(ids))
        guard !unique.isEmpty else { return [] }
        let rows: [ProfileRow] = try await client.from("profiles")
            .select("id,username,display_name,avatar_url,city")
            .in("id", values: unique.map { $0.uuidString.lowercased() })
            .execute().value
        return Self.people(from: rows)
    }

    private static func people(from rows: [ProfileRow]) -> [PersonResult] {
        rows.map { row in
            PersonResult(
                id: row.id,
                username: row.username ?? "user",
                displayName: row.display_name,
                avatarURL: AvatarStorage.publicURL(path: row.avatar_url),
                city: row.city
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func requireClient() throws -> SupabaseClient {
        guard let client else { throw ProfileConnectionsError.notConfigured }
        return client
    }

    private static func httpsURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), url.scheme?.lowercased() == "https" else { return nil }
        return url
    }
}

// MARK: - ViewModel

@MainActor @Observable
final class ProfileConnectionsViewModel {

    enum State: Equatable { case loading, loaded, failed }

    var selectedTab: ProfileConnectionsTab
    private(set) var state: State = .loading
    private(set) var followers: [PersonResult] = []
    private(set) var following: [PersonResult] = []
    private(set) var artists: [FollowedArtistItem] = []
    private(set) var unfollowedArtistKeys: Set<String> = []
    private(set) var inFlightArtistKeys: Set<String> = []
    var toast: WBToastContent?

    @ObservationIgnored private let userID: UUID?
    @ObservationIgnored private let store: any ProfileConnectionsStoring

    init(
        userID: UUID?,
        initialTab: ProfileConnectionsTab = .following,
        store: (any ProfileConnectionsStoring)? = nil
    ) {
        self.userID = userID
        self.selectedTab = initialTab
        self.store = store ?? SupabaseProfileConnectionsStore()
    }

    func isFollowingArtist(_ artist: FollowedArtistItem) -> Bool {
        !unfollowedArtistKeys.contains(artist.id)
    }

    func load() async {
        guard let userID else {
            state = .loaded
            return
        }
        state = .loading
        await fetch(userID: userID)
    }

    func refresh() async {
        guard let userID else { return }
        await fetch(userID: userID)
    }

    func toggleArtistFollow(_ artist: FollowedArtistItem) async {
        guard let userID, !inFlightArtistKeys.contains(artist.id) else { return }
        let currentlyFollowing = isFollowingArtist(artist)
        inFlightArtistKeys.insert(artist.id)
        if currentlyFollowing {
            unfollowedArtistKeys.insert(artist.id)
        } else {
            unfollowedArtistKeys.remove(artist.id)
        }
        defer { inFlightArtistKeys.remove(artist.id) }
        do {
            if currentlyFollowing {
                try await store.unfollowArtist(userID: userID, artistName: artist.name)
            } else {
                try await store.followArtist(userID: userID, artistName: artist.name)
            }
        } catch {
            logger.error("Artist follow toggle failed: \(error)")
            if currentlyFollowing {
                unfollowedArtistKeys.remove(artist.id)
            } else {
                unfollowedArtistKeys.insert(artist.id)
            }
            toast = WBToastContent(message: "Couldn't update \(artist.name). Try again.", variant: .error)
        }
    }

    private func fetch(userID: UUID) async {
        do {
            async let followersTask = store.loadFollowers(userID: userID)
            async let followingTask = store.loadFollowing(userID: userID)
            async let artistsTask = store.loadFollowedArtists(userID: userID)
            let (loadedFollowers, loadedFollowing, loadedArtists) = try await (followersTask, followingTask, artistsTask)
            followers = loadedFollowers
            following = loadedFollowing
            artists = loadedArtists
            unfollowedArtistKeys = []
            state = .loaded
        } catch {
            logger.error("Connections load failed: \(error)")
            state = .failed
        }
    }
}
