//
//  ExploreFriendsGoingView.swift
//  wristband
//
//  The list pushed from "Friends going" in Explore detail (issue #156): every followed person
//  who is going, as `PersonRow`s. A row opens the friend's profile.
//

import SwiftUI

struct ExploreFriendsGoingView: View {

    @State private var viewModel: ExploreFriendsGoingViewModel
    @State private var pushedFriend: FriendRef?

    init(event: ExploreEvent, repository: any ExploreRepository = SupabaseExploreRepository.live) {
        _viewModel = State(initialValue: ExploreFriendsGoingViewModel(eventID: event.id, repository: repository))
    }

    var body: some View {
        ScrollView {
            content
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.xs)
        }
        .background(Color.wbPaper)
        .navigationTitle("Friends going")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pushedFriend) { FriendProfileView(friend: $0) }
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.xxl)
                .accessibilityLabel("Loading friends going")
        case .loaded(let people):
            LazyVStack(spacing: 0) {
                ForEach(people) { person in
                    PersonRow(person: person) { pushedFriend = person.friendRef }
                }
            }
        case .empty:
            message("No friends going yet")
        case .failed:
            VStack(spacing: Spacing.sm) {
                message("Couldn't load friends going")
                Button("Retry") { Task { await viewModel.retry() } }
                    .buttonStyle(.wbPill)
                    .accessibilityLabel("Retry loading friends going")
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .wbType(.importTitle)
            .foregroundStyle(Color.wbSecondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xxl)
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewFriendsFailure: Error {}

private struct PreviewFriendsRepository: ExploreRepository {
    enum Mode: Sendable { case loaded, empty, failed, hanging }
    let mode: Mode

    func events(_ query: ExploreQuery) async throws -> [ExploreEvent] { [] }
    func search(_ query: ExploreSearchQuery) async throws -> [ExploreEvent] { [] }
    func setRSVP(eventID: UUID, status: RSVPStatus?) async throws {}
    func picks(for request: ExplorePickRequest) async throws -> [ExplorePick] { [] }
    func myCity() async throws -> String? { nil }
    func friendsGoing(eventID: UUID) async throws -> [PersonResult] {
        switch mode {
        case .loaded: return PreviewPeopleSearch.people
        case .empty: return []
        case .failed: throw PreviewFriendsFailure()
        case .hanging:
            try await Task.sleep(for: .seconds(3600))
            return []
        }
    }
}

private func previewFriends(_ mode: PreviewFriendsRepository.Mode) -> some View {
    NavigationStack {
        ExploreFriendsGoingView(event: ExploreFixtures.nightFever, repository: PreviewFriendsRepository(mode: mode))
    }
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}

#Preview("Friends going · loaded") { previewFriends(.loaded) }
#Preview("Friends going · loading") { previewFriends(.hanging) }
#Preview("Friends going · empty") { previewFriends(.empty) }
#Preview("Friends going · failed") { previewFriends(.failed) }
#Preview("Friends going · AX5") {
    previewFriends(.loaded).environment(\.dynamicTypeSize, .accessibility5)
}
#endif
