//
//  PersonRow.swift
//  wristband
//
//  A person with a Follow pill: onboarding Friends step and the Search sheet (F9-05).
//  Needs `FriendsStore` in the environment.
//

import SwiftUI

struct PersonRow: View {

    private static let avatarDiameter: CGFloat = 44

    let person: PersonResult
    /// When set, the text area is a button (Search opens the Friend profile). Nil is inert (onboarding).
    var onOpen: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(FriendsStore.self) private var friends

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
    }

    var body: some View {
        let state = friends.state(for: person.id)
        layout {
            identity
            FollowButton(userID: person.id, name: person.name)
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(person.name), \(person.subtitle.replacingOccurrences(of: " · ", with: ", "))")
        .accessibilityHint(onOpen == nil ? "" : "Opens profile")
        .accessibilityAction(named: state.title) {
            guard person.id != friends.currentUserID else { return }
            Task { await friends.toggle(person.id) }
        }
    }

    @ViewBuilder
    private var identity: some View {
        if let onOpen {
            Button(action: onOpen) { identityContent }.buttonStyle(.plain)
        } else {
            identityContent
        }
    }

    private var identityContent: some View {
        HStack(spacing: Spacing.sm) {
            AvatarView(url: person.avatarURL, initial: person.initials, seed: person.id,
                       diameter: Self.avatarDiameter, type: .avatarMedium)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Text(person.subtitle)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
        .contentShape(Rectangle())
    }
}

#if DEBUG
#Preview("PersonRow") {
    VStack(spacing: 0) {
        ForEach(PreviewPeopleSearch.people) { PersonRow(person: $0, onOpen: {}) }
    }
    .padding(.horizontal, Spacing.lg)
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}

#Preview("PersonRow, AX5") {
    PersonRow(person: PreviewPeopleSearch.people[0])
        .padding(.horizontal, Spacing.lg)
        .environment(\.dynamicTypeSize, .accessibility5)
        .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(), currentUserID: { PreviewFollowsClient.me }))
}
#endif
