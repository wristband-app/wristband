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

    /// `.pill` is the compact row button; `.wide` is the full-width Friend profile button (V4Friend).
    enum Style { case pill, wide }

    let userID: UUID
    /// Used for the VoiceOver label only.
    let name: String
    var style: Style = .pill

    /// V4Friend: Following button height 44px.
    static let wideHeight: CGFloat = 44

    @Environment(FriendsStore.self) private var friends

    private var isLoading: Bool {
        friends.loadState == .idle || friends.loadState == .loading
    }

    var body: some View {
        if userID != friends.currentUserID {
            let state = friends.state(for: userID)
            Group {
                switch style {
                case .pill:
                    Button(state.title) { toggle() }
                        .buttonStyle(WBPillButtonStyle(state.tint))
                        .fixedSize()
                case .wide:
                    Button { toggle() } label: { wideLabel(state) }
                        .buttonStyle(.wbPress)
                }
            }
            .disabled(isLoading)
            .wbAnimation(Motion.standard, value: state)
            .accessibilityLabel("\(state.title) \(name)")
            .accessibilityHint(state == .following ? "Double tap to unfollow." : "")
            .accessibilityValue(isLoading ? "Loading" : "")
            .task { await friends.loadIfNeeded() }
        }
    }

    private func toggle() {
        Task { await friends.toggle(userID) }
    }

    /// Following = Fill and Ink with a checkmark; otherwise Ink and Paper. Disabled = Fill and Secondary.
    private func wideLabel(_ state: FollowState) -> some View {
        let isFollowing = state == .following
        let background: Color = isLoading ? .wbFill : (isFollowing ? .wbFill : .wbInk)
        let foreground: Color = isLoading ? .wbSecondary : (isFollowing ? .wbInk : .wbPaper)
        return HStack(spacing: 6) { // V4Friend: gap 6px
            if isFollowing { Image(systemName: "checkmark").fontWeight(.bold) }
            Text(state.title)
        }
        .wbType(.wideButtonLabel)
        .foregroundStyle(foreground)
        .multilineTextAlignment(.center)
        .padding(.horizontal, Spacing.md)
        .frame(maxWidth: .infinity, minHeight: Self.wideHeight)
        .background(Capsule().fill(background))
        .contentShape(Capsule())
    }
}

// MARK: - Previews

#if DEBUG
private struct FollowButtonPreview: View {
    @State private var friends: FriendsStore
    private let style: FollowButton.Style

    init(_ mode: PreviewFollowsClient.Mode, style: FollowButton.Style = .pill) {
        self.style = style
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

    @ViewBuilder
    private func row(_ name: String, _ id: UUID) -> some View {
        if style == .wide {
            FollowButton(userID: id, name: name, style: .wide)
        } else {
            pillRow(name, id)
        }
    }

    private func pillRow(_ name: String, _ id: UUID) -> some View {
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
#Preview("Wide · states") { FollowButtonPreview(.loaded, style: .wide) }
#Preview("Wide · loading") { FollowButtonPreview(.loading, style: .wide) }
#Preview("Wide · AX5") {
    FollowButtonPreview(.loaded, style: .wide).environment(\.dynamicTypeSize, .accessibility5)
}
#endif
