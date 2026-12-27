//
//  FriendProfileView.swift
//  wristband
//
//  Friend profile. Design: design/v8/Friend.dc.html.
//  Header, Following + Share, your two stacks side by side, "You were both there" and the rest of
//  their wristbands. Pushed from a Feed card or an Activity row. Everything shown is limited to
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
            together
            bothThere
            theirWristbands
        }
    }

    /// Header and the Following / Share row. Shown while loading too, seeded from the `FriendRef`.
    private var profileTop: some View {
        VStack(alignment: .leading, spacing: 0) {
            FriendHeaderView(
                header: viewModel.header, followsYou: friends.followers.contains(friend.id),
                summary: viewModel.state == .loaded ? viewModel.stats.summary : nil
            )
            HStack(spacing: Spacing.xs) {
                FollowButton(userID: friend.id, name: viewModel.header.name, style: .wide)
                shareButton
            }
            .padding(.top, Spacing.md)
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

    // MARK: Nights together

    @ViewBuilder
    private var together: some View {
        let count = viewModel.common.count
        if count > 0 {
            let shared = Set(viewModel.common.map(\.id))
            VStack(spacing: Spacing.sm) {
                Text("\(count) \(count == 1 ? "night" : "nights") together")
                    .wbType(.largeTitle)
                    .foregroundStyle(Color.wbInk)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText())
                    .accessibilityAddTraits(.isHeader)
                HStack(alignment: .bottom, spacing: Spacing.xs) {
                    tower("You", viewModel.myWristbands, shared: shared)
                    tower(viewModel.header.firstName, viewModel.wristbands, shared: shared)
                }
                Text("Shows in colour are the ones you share")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbInkMuted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xl)
            .padding(.horizontal, Spacing.xs)
            .background(Color.wbFill, in: .rect(cornerRadius: Radius.sheet, style: .continuous))
            .padding(.top, Spacing.xl)
        }
    }

    private func tower(_ name: String, _ items: [ProfileWristband], shared: Set<UUID>) -> some View {
        VStack(spacing: Spacing.xxs) {
            WristbandTower(
                bands: FriendInsights.tower(of: items, shared: shared), radiusX: 56, pageColor: .wbFill,
                label: "\(name): \(ProfileInsights.showsText(items.count)), \(shared.count) in common"
            )
            Text(name)
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: You were both there

    @ViewBuilder
    private var bothThere: some View {
        if !viewModel.common.isEmpty {
            let common = viewModel.common
            let isCollapsed = !showsAllCommon && common.count > Self.initiallyShownCommonCount
            let shown = isCollapsed ? Array(common.prefix(Self.initiallyShownCommonCount)) : common
            sectionTitle("You were both there")
            CommonShowColumns(friendFirstName: viewModel.header.firstName)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown) { show in
                    CommonShowRow(show: show, friendFirstName: viewModel.header.firstName) { open(show.event) }
                        .transition(.opacity)
                }
                if isCollapsed {
                    Button("Show all \(common.count)") { showsAllCommon = true }
                        .buttonStyle(.wbTextInk)
                        .frame(minHeight: Self.touchTarget)
                        .accessibilityLabel("Show all \(common.count) shows in common")
                }
            }
            .wbAnimation(Motion.standard, value: showsAllCommon)
        }
    }

    // MARK: Their wristbands

    @ViewBuilder
    private var theirWristbands: some View {
        let shared = Set(viewModel.common.map(\.id))
        let others = viewModel.wristbands.filter { !shared.contains($0.event.id) }
        if !others.isEmpty || shared.isEmpty {
            sectionTitle(viewModel.header.wristbandsTitle(hasCommon: !shared.isEmpty))
        }
        if viewModel.wristbands.isEmpty {
            Text(friends.following.contains(friend.id)
                 ? "No wristbands yet."
                 : "\(viewModel.header.firstName)'s friends-only wristbands show up once you follow them.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.xs)
        } else {
            LazyVStack(spacing: Spacing.xs) {
                ForEach(others) { item in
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
            .padding(.top, Spacing.sm)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
            .padding(.top, Spacing.xxl)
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
            Image(systemName: "ellipsis") // the glass bar button supplies the 44pt circle
                .foregroundStyle(Color.wbInk)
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
            RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous)
                .fill(Color.wbFill)
                .frame(height: 260)
                .padding(.top, Spacing.xl)
            VStack(spacing: Spacing.xs) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule()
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
