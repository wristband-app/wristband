//
//  FollowButton.swift
//  wristband
//
//  Follow / Following / Follow back pill for any user id (F7-01).
//  Hosts attach `.wbToast($friends.toast)` once, on the frontmost surface.
//  A host that combines a row into one accessibility element must add
//  `.accessibilityAction(named: state.title)` calling `friends.toggle`.
//
//  The tap starts an unstructured Task on purpose: `.task` would cancel the write
//  when the screen disappears.
//

import SwiftUI

struct FollowButton: View {

    let userID: UUID
    /// Used for the VoiceOver label only.
    let name: String

    @Environment(FriendsStore.self) private var friends

    private var isLoading: Bool {
        friends.loadState == .idle || friends.loadState == .loading
    }

    var body: some View {
        if userID != friends.currentUserID {
            let state = friends.state(for: userID)
            Button(state.title) {
                Task { await friends.toggle(userID) }
            }
            .buttonStyle(WBPillButtonStyle(state.tint))
            .fixedSize()
            .disabled(isLoading)
            .wbAnimation(Motion.standard, value: state)
            .accessibilityLabel("\(state.title) \(name)")
            .accessibilityHint(state == .following ? "Double tap to unfollow." : "")
            .accessibilityValue(isLoading ? "Loading" : "")
            .task { await friends.loadIfNeeded() }
        }
    }
}

// MARK: - Previews

#if DEBUG
private struct FollowButtonPreview: View {
    @State private var friends: FriendsStore

    init(_ mode: PreviewFollowsClient.Mode) {
        let client = PreviewFollowsClient(mode)
        _friends = State(initialValue: FriendsStore(
            reader: client, writer: client, currentUserID: { PreviewFollowsClient.me }))
    }

    var body: some View {
        @Bindable var friends = friends
        VStack(spacing: Spacing.md) {
            row("Maya Chen", PreviewFollowsClient.maya)
            row("Dev Patel", PreviewFollowsClient.dev)
            row("Nina Kaur", PreviewFollowsClient.nina)
            row("You", PreviewFollowsClient.me)
        }
        .padding(.horizontal, Spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.wbPaper)
        .wbToast($friends.toast)
        .environment(friends)
    }

    private func row(_ name: String, _ id: UUID) -> some View {
        HStack(spacing: Spacing.sm) {
            InitialsAvatar(initial: String(name.prefix(1)), seed: id, diameter: 44)
            Text(name).wbType(.body).foregroundStyle(Color.wbInk)
            Spacer()
            FollowButton(userID: id, name: name)
        }
    }
}

#Preview("States") { FollowButtonPreview(.loaded) }
#Preview("Failing writes") { FollowButtonPreview(.failingWrites) }
#Preview("Loading") { FollowButtonPreview(.loading) }
#Preview("AX5") {
    FollowButtonPreview(.loaded).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Reduce Motion") {
    FollowButtonPreview(.loaded).environment(\.wbReduceMotion, true)
}
#endif
