//
//  FriendHeaderView.swift
//  wristband
//
//  Avatar, name and "City · follows you" (V4Friend lines 17-18). Stacks at accessibility sizes.
//

import SwiftUI

struct FriendHeaderView: View {

    let header: FriendHeader
    let followsYou: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        let layout = isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: 14)) // V4Friend line 17: gap 14px
        let subtitle = header.subtitle(followsYou: followsYou)
        layout {
            AvatarView(url: header.avatarURL, initial: header.initials, seed: header.userID, diameter: 68) // V4Friend: 68px
            VStack(alignment: .leading, spacing: 0) {
                Text(header.name)
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(isAccessibilitySize ? nil : 1)
                if let subtitle {
                    Text(subtitle)
                        .wbType(.profileHandle)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(isAccessibilitySize ? nil : 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([header.name, subtitle].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isHeader)
    }
}

#if DEBUG
// Previews use DEBUG-only fixtures, so they compile out of Release.
#Preview("FriendHeaderView · city and follows you") {
    FriendHeaderView(header: FriendFixtures.header, followsYou: true)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FriendHeaderView · no subtitle") {
    FriendHeaderView(header: FriendHeader(ref: FriendFixtures.ref), followsYou: false)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FriendHeaderView · AX5") {
    FriendHeaderView(header: FriendFixtures.header, followsYou: true)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
