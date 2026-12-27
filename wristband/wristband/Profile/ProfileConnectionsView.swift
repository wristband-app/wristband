//
//  ProfileConnectionsView.swift
//  wristband
//
//  Lists the signed-in user's followers, followed people, and followed artists from Profile.
//

import SwiftUI

struct ProfileConnectionsView: View {

    @State private var viewModel: ProfileConnectionsViewModel
    @State private var pushedFriend: FriendRef?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    init(
        userID: UUID?,
        initialTab: ProfileConnectionsTab = .following,
        viewModel: ProfileConnectionsViewModel? = nil
    ) {
        _viewModel = State(initialValue: viewModel ?? ProfileConnectionsViewModel(userID: userID, initialTab: initialTab))
    }

    var body: some View {
        VStack(spacing: 0) {
            WBSegmentedControl(
                selection: Binding(
                    get: { viewModel.selectedTab },
                    set: { next in
                        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                            viewModel.selectedTab = next
                        }
                    }
                ),
                options: ProfileConnectionsTab.allCases,
                title: \.title,
                accessibilityLabel: "Connections"
            )
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.md)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    content
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.xl)
            }
            .refreshable { await viewModel.refresh() }
        }
        .background(Color.wbPaper)
        .navigationTitle(viewModel.selectedTab.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pushedFriend) { FriendProfileView(friend: $0) }
        .wbToast($viewModel.toast)
        .task { await viewModel.load() }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            skeletonList
        case .failed:
            errorState
        case .loaded:
            switch viewModel.selectedTab {
            case .followers:
                peopleList(
                    viewModel.followers,
                    emptyTitle: "No followers yet.",
                    emptyBody: "When someone follows you, they'll show up here."
                )
            case .following:
                peopleList(
                    viewModel.following,
                    emptyTitle: "Not following anyone yet.",
                    emptyBody: "Find friends from Search to see their wristbands and shows."
                )
            case .artists:
                artistsList
            }
        }
    }

    @ViewBuilder
    private func peopleList(_ people: [PersonResult], emptyTitle: String, emptyBody: String) -> some View {
        if people.isEmpty {
            emptyState(title: emptyTitle, body: emptyBody)
        } else {
            ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                if index > 0 { hairline }
                PersonRow(person: person) { pushedFriend = person.friendRef }
            }
        }
    }

    @ViewBuilder
    private var artistsList: some View {
        if viewModel.artists.isEmpty {
            emptyState(
                title: "No followed artists yet.",
                body: "Follow artists in Explore to surface their upcoming shows in For you."
            )
        } else {
            ForEach(Array(viewModel.artists.enumerated()), id: \.element.id) { index, artist in
                if index > 0 { hairline }
                FollowedArtistRow(
                    artist: artist,
                    index: index,
                    isFollowing: viewModel.isFollowingArtist(artist),
                    isInFlight: viewModel.inFlightArtistKeys.contains(artist.id)
                ) {
                    Task { await viewModel.toggleArtistFollow(artist) }
                }
            }
        }
    }

    private var skeletonList: some View {
        VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { index in
                if index > 0 { hairline }
                HStack(spacing: Spacing.sm) {
                    Circle()
                        .fill(Color.wbFill)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.wbFill)
                            .frame(width: 132, height: 15)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.wbFill)
                            .frame(width: 88, height: 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Capsule()
                        .fill(Color.wbFill)
                        .frame(width: 84, height: 34)
                }
                .padding(.vertical, Spacing.sm)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading \(viewModel.selectedTab.title.lowercased())")
    }

    private func emptyState(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
            Text(body)
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.lg)
    }

    private var errorState: some View {
        VStack(spacing: Spacing.md) {
            Text("Couldn't load your \(viewModel.selectedTab.title.lowercased()).")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            Button("Retry") { Task { await viewModel.load() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }

    private var hairline: some View {
        Rectangle().fill(Color.wbHairline).frame(height: 1)
    }
}

// MARK: - FollowedArtistRow

private struct FollowedArtistRow: View {

    private static let avatarDiameter: CGFloat = 44

    let artist: FollowedArtistItem
    let index: Int
    let isFollowing: Bool
    let isInFlight: Bool
    let onToggle: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        layout {
            HStack(spacing: Spacing.sm) {
                artwork
                    .frame(width: Self.avatarDiameter, height: Self.avatarDiameter)
                    .clipShape(Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(artist.name)
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    if let subtitle = artist.genreSubtitle {
                        Text(subtitle)
                            .wbType(.meta)
                            .foregroundStyle(Color.wbSecondary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            }
            Button(isFollowing ? "Following" : "Follow", action: onToggle)
                .buttonStyle(WBPillButtonStyle(isFollowing ? .fill : .ink))
                .disabled(isInFlight)
                .accessibilityLabel("\(isFollowing ? "Following" : "Follow") \(artist.name)")
                .accessibilityHint(isFollowing ? "Double tap to unfollow" : "Double tap to follow")
        }
        .padding(.vertical, Spacing.xs)
    }

    @ViewBuilder
    private var artwork: some View {
        if let url = artist.primaryPhotoURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    if let fallback = artist.fallbackPhotoURL {
                        AsyncImage(url: fallback) { fallbackPhase in
                            switch fallbackPhase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            case .empty:
                                Circle().fill(Color.wbFill)
                            case .failure:
                                monogram
                            @unknown default:
                                monogram
                            }
                        }
                    } else {
                        monogram
                    }
                case .empty:
                    Circle().fill(Color.wbFill)
                @unknown default:
                    monogram
                }
            }
        } else {
            monogram
        }
    }

    private var monogram: some View {
        ZStack {
            Circle().fill(Color.wbInk)
            Text(ArtistCatalog.monogram(for: artist.name))
                .wbType(.avatarMedium)
                .foregroundStyle(Color.wbPaper)
        }
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewConnectionsStore: ProfileConnectionsStoring {
    var empty = false
    var fails = false
    var stalls = false

    func loadFollowers(userID: UUID) async throws -> [PersonResult] {
        if stalls { try await Task.sleep(for: .seconds(600)) }
        if fails { throw ProfileConnectionsError.notConfigured }
        return empty ? [] : PreviewPeopleSearch.people
    }

    func loadFollowing(userID: UUID) async throws -> [PersonResult] {
        if stalls { try await Task.sleep(for: .seconds(600)) }
        if fails { throw ProfileConnectionsError.notConfigured }
        return empty ? [] : Array(PreviewPeopleSearch.people.prefix(2))
    }

    func loadFollowedArtists(userID: UUID) async throws -> [FollowedArtistItem] {
        if stalls { try await Task.sleep(for: .seconds(600)) }
        if fails { throw ProfileConnectionsError.notConfigured }
        return empty ? [] : [
            FollowedArtistItem(name: "Daniel Caesar", genres: ["r&b", "soul"]),
            FollowedArtistItem(name: "Tiffany Day", genres: ["indie pop"]),
            FollowedArtistItem(name: "Fred again..", genres: ["electronic", "house"]),
        ]
    }

    func followArtist(userID: UUID, artistName: String) async throws {}
    func unfollowArtist(userID: UUID, artistName: String) async throws {}
}

#Preview("Connections · Artists") {
    NavigationStack {
        ProfileConnectionsView(
            userID: UUID(),
            initialTab: .artists,
            viewModel: ProfileConnectionsViewModel(userID: UUID(), initialTab: .artists, store: PreviewConnectionsStore())
        )
    }
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}

#Preview("Connections · Followers") {
    NavigationStack {
        ProfileConnectionsView(
            userID: UUID(),
            initialTab: .followers,
            viewModel: ProfileConnectionsViewModel(userID: UUID(), initialTab: .followers, store: PreviewConnectionsStore())
        )
    }
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}

#Preview("Connections · Loading") {
    NavigationStack {
        ProfileConnectionsView(
            userID: UUID(),
            initialTab: .artists,
            viewModel: ProfileConnectionsViewModel(userID: UUID(), initialTab: .artists, store: PreviewConnectionsStore(stalls: true))
        )
    }
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}

#Preview("Connections · AX5") {
    NavigationStack {
        ProfileConnectionsView(
            userID: UUID(),
            initialTab: .artists,
            viewModel: ProfileConnectionsViewModel(userID: UUID(), initialTab: .artists, store: PreviewConnectionsStore())
        )
    }
    .environment(\.dynamicTypeSize, .accessibility5)
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}
#endif
