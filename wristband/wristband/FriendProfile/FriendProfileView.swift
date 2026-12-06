//
//  FriendProfileView.swift
//  wristband
//
//  B16 Friend profile (F7-05). Design: design/v4/screens/V4Friend.dc.html.
//  Native back button, header, Following + Share, stat band, "You were both there" and the friend's
//  wristbands. Pushed from a Feed card or an Activity row. Everything shown is limited to
//  what wristbands RLS lets you see.
//
//  Refresh triggers: first appearance, pull-to-refresh, Event detail popping back (logging a
//  show changes "in common") and a follow toggle for this person finishing (visibility changes).
//

import SwiftUI

struct FriendProfileView: View {

    let friend: FriendRef

    @State private var viewModel: FriendProfileViewModel
    @State private var pushedEvent: Event?
    @State private var showsAllCommon = false
    @State private var showsReport = false
    @State private var confirmsBlock = false

    @Environment(FriendsStore.self) private var friends
    @Environment(AppShell.self) private var shell: AppShell?

    private static let initiallyShownCommonCount = 3
    private static let touchTarget: CGFloat = 44

    init(
        friend: FriendRef,
        viewModel: FriendProfileViewModel? = nil
    ) {
        self.friend = friend
        _viewModel = State(initialValue: viewModel ?? FriendProfileViewModel(friend: friend))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.xxs)
            .padding(.bottom, Spacing.xl)
        }
        .refreshable { await viewModel.refresh() }
        .background(Color.wbPaper)
        .navigationTitle(viewModel.header.handle ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if let handle = viewModel.header.handle {
                    Text(handle).wbType(.navTitle).foregroundStyle(Color.wbInk).lineLimit(1)
                }
            }
            if friend.id != friends.currentUserID {
                ToolbarItem(placement: .topBarTrailing) { safetyMenu }
            }
        }
        .confirmationDialog("Block \(viewModel.label)?", isPresented: $confirmsBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) {
                Task { if await viewModel.block() { await friends.reload() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They won't be able to see your profile or wristbands, or follow you, and you won't see theirs. They won't be told.")
        }
        .sheet(isPresented: $showsReport) {
            ReportSheet(target: ReportTarget(userID: friend.id, label: viewModel.label)) { blocked in
                if blocked {
                    viewModel.markBlocked()
                    Task { await friends.reload() }
                }
            }
        }
        .navigationDestination(item: $pushedEvent) { EventDetailView(event: $0) }
        .onChange(of: pushedEvent != nil) { _, isShown in
            if !isShown { Task { await viewModel.refresh() } }
        }
        // Reveal Done can switch tabs while an event is pushed: pop only the event.
        .onChange(of: shell?.selectedTab) { _, _ in pushedEvent = nil }
        .onChange(of: friends.inFlightIDs.contains(friend.id)) { wasInFlight, isInFlight in
            if wasInFlight && !isInFlight { Task { await viewModel.refresh() } }
        }
        .wbToast(toastBinding)
        .task { await viewModel.load() }
    }

    private var toastBinding: Binding<WBToastContent?> {
        Binding(
            get: { viewModel.toast ?? friends.toast },
            set: { newValue in
                if newValue == nil {
                    if viewModel.toast != nil {
                        viewModel.toast = nil
                    } else {
                        friends.toast = nil
                    }
                } else {
                    viewModel.toast = newValue
                }
            }
        )
    }

    private func open(_ event: Event) {
        guard pushedEvent == nil else { return }
        pushedEvent = event
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            profileTop
            skeleton
        case .failed:
            messageState("We couldn't load this profile.", showsRetry: true)
        case .notFound:
            if viewModel.isBlocked {
                blockedState
            } else {
                messageState("This account isn't available.", showsRetry: false)
            }
        case .loaded:
            profileTop
            statBand(viewModel.stats)
            bothThere
            theirWristbands
        }
    }

    /// Header and the Following / Share row. Shown while loading too, seeded from the `FriendRef`.
    private var profileTop: some View {
        VStack(alignment: .leading, spacing: 0) {
            FriendHeaderView(header: viewModel.header, followsYou: friends.followers.contains(friend.id))
            HStack(spacing: 10) { // V4Friend line 19: gap 10px
                FollowButton(userID: friend.id, name: viewModel.header.name, style: .wide)
                shareButton
            }
            .padding(.top, Spacing.md) // V4Friend line 19: margin-top 16px
        }
    }

    private var shareButton: some View {
        ShareLink(item: ShareText.person(viewModel.header)) {
            Image(systemName: "square.and.arrow.up")
                .imageScale(.large)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Color.wbInk)
                .frame(minWidth: Self.touchTarget, minHeight: Self.touchTarget)
                .background(Circle().fill(Color.wbFill))
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel("Share profile")
        .accessibilityHint("Shares \(viewModel.header.firstName)'s name and username.")
    }

    private func statBand(_ stats: FriendStats) -> some View {
        ProfileStatBand(cells: [
            .init(value: "\(stats.shows)", label: "shows", spoken: ProfileInsights.showsText(stats.shows)),
            .init(value: stats.averageText, label: "average",
                  spoken: stats.averageText == "–" ? "No average yet" : "Average score \(stats.averageText)"),
            .init(value: "\(stats.inCommon)", label: "in common",
                  spoken: "\(ProfileInsights.showsText(stats.inCommon)) in common", isHighlighted: true),
        ])
        .padding(.top, Spacing.lg) // V4Friend line 20: margin-top 20px
    }

    // MARK: You were both there

    @ViewBuilder
    private var bothThere: some View {
        if !viewModel.common.isEmpty {
            let common = viewModel.common
            let isCollapsed = !showsAllCommon && common.count > Self.initiallyShownCommonCount
            let shown = isCollapsed ? Array(common.prefix(Self.initiallyShownCommonCount)) : common
            sectionTitle("You were both there")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown) { show in
                    CommonShowRow(show: show, friendFirstName: viewModel.header.firstName) { open(show.event) }
                    if show.id != shown.last?.id {
                        Rectangle().fill(Color.wbHairline).frame(height: 1)
                    }
                }
                if isCollapsed {
                    Button("Show all \(common.count)") { showsAllCommon = true }
                        .buttonStyle(.wbTextInk)
                        .frame(minHeight: Self.touchTarget)
                        .accessibilityLabel("Show all \(common.count) shows in common")
                }
            }
            .padding(.top, 6) // V4Friend line 22: margin-top 6px
            .wbAnimation(Motion.standard, value: showsAllCommon)
        }
    }

    // MARK: Their wristbands

    @ViewBuilder
    private var theirWristbands: some View {
        sectionTitle(viewModel.header.wristbandsTitle)
        if viewModel.wristbands.isEmpty {
            Text(friends.following.contains(friend.id)
                 ? "No wristbands yet."
                 : "\(viewModel.header.firstName)'s friends-only wristbands show up once you follow them.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.xs)
        } else {
            LazyVStack(spacing: Spacing.xs) { // V4Friend line 28: gap 8px
                ForEach(viewModel.wristbands) { item in
                    Button { open(item.event) } label: {
                        WristbandView(
                            wristband: item.wristband, size: .row,
                            variant: .friend(ownerFirstName: viewModel.header.firstName)
                        )
                    }
                    .buttonStyle(.wbPress)
                    .accessibilityHint("Opens the show")
                }
            }
            .padding(.top, 10) // V4Friend line 28: margin-top 10px
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
            .padding(.top, 22) // V4Friend line 21: margin-top 22px
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Report and block

    private var safetyMenu: some View {
        Menu {
            Button("Report \(viewModel.label)", systemImage: "flag") { showsReport = true }
            if viewModel.isBlocked {
                Button("Unblock \(viewModel.label)", systemImage: "hand.raised.slash") {
                    Task { await viewModel.unblock() }
                }
            } else {
                Button("Block \(viewModel.label)", systemImage: "hand.raised", role: .destructive) {
                    confirmsBlock = true
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(Color.wbInk)
                .frame(minWidth: Self.touchTarget, minHeight: Self.touchTarget)
                .contentShape(Rectangle())
        }
        .disabled(viewModel.isUpdatingBlock)
        .accessibilityLabel("More options")
        .accessibilityHint("Report or block \(viewModel.label)")
    }

    private var blockedState: some View {
        VStack(spacing: Spacing.md) {
            Text("You blocked \(viewModel.label).")
                .wbType(.body)
                .foregroundStyle(Color.wbInk)
            Text("You won't see each other's profiles or wristbands.")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            Button("Unblock") { Task { await viewModel.unblock() } }
                .buttonStyle(.wbFill)
                .disabled(viewModel.isUpdatingBlock)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }

    // MARK: Loading and errors

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            statBand(.placeholder)
            VStack(spacing: Spacing.xs) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                        .fill(Color.wbFill)
                        .frame(minHeight: 56) // WristbandView row height
                }
            }
            .padding(.top, Spacing.xl)
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading this profile")
    }

    private func messageState(_ message: String, showsRetry: Bool) -> some View {
        VStack(spacing: Spacing.md) {
            Text(message)
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            if showsRetry {
                Button("Retry") { Task { await viewModel.retry() } }
                    .buttonStyle(.wbFill)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }
}

// MARK: - Previews

#if DEBUG
private struct FriendProfilePreview: View {
    var mode: PreviewFriendProfileReader.Mode = .loaded
    var pushed = false
    @State private var friends: FriendsStore

    init(mode: PreviewFriendProfileReader.Mode = .loaded, pushed: Bool = false) {
        self.mode = mode
        self.pushed = pushed
        let client = PreviewFollowsClient(.loaded)
        _friends = State(initialValue: FriendsStore(
            reader: client, writer: client, currentUserID: { PreviewFollowsClient.me }))
    }

    var body: some View {
        let model = FriendProfileViewModel(friend: FriendFixtures.ref, reader: PreviewFriendProfileReader(mode: mode))
        NavigationStack {
            if pushed {
                Color.wbPaper.navigationDestination(isPresented: .constant(true)) {
                    FriendProfileView(friend: FriendFixtures.ref, viewModel: model)
                }
            } else {
                FriendProfileView(friend: FriendFixtures.ref, viewModel: model)
            }
        }
            .environment(friends)
            .environment(AppShell())
    }
}

#Preview("Friend · loaded") { FriendProfilePreview() }
#Preview("Friend · no common") { FriendProfilePreview(mode: .noCommon) }
#Preview("Friend · empty, both there") { FriendProfilePreview(mode: .empty) }
#Preview("Friend · loading") { FriendProfilePreview(mode: .loading) }
#Preview("Friend · failed") { FriendProfilePreview(mode: .failing) }
#Preview("Friend · not found") { FriendProfilePreview(mode: .notFound) }
#Preview("Friend · pushed") { FriendProfilePreview(pushed: true) }
#Preview("Friend · AX5") { FriendProfilePreview().environment(\.dynamicTypeSize, .accessibility5) }
#endif
