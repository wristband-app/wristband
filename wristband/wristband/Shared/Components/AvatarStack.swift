//
//  AvatarStack.swift
//  wristband
//
//  Overlapping round avatars, at most three. The surrounding row speaks for it.
//

import SwiftUI

struct AvatarStack: View {

    let friends: [FriendRef]
    var diameter: CGFloat = 24
    var type: WBType = .overline

    var body: some View {
        HStack(spacing: -diameter / 4) {
            ForEach(friends.prefix(3)) { friend in
                AvatarView(
                    url: friend.avatarURL,
                    initial: String((friend.displayName ?? friend.username ?? "?").prefix(1)).uppercased(),
                    seed: friend.id, diameter: diameter, type: type
                )
                .overlay(Circle().strokeBorder(Color.wbPaper, lineWidth: 2))
            }
        }
    }
}

#Preview("Avatar stack") {
    let friends = ["Maya", "Dev", "Sam"].map { FriendRef(id: UUID(), displayName: $0, username: nil, avatarURL: nil) }
    VStack {
        AvatarStack(friends: friends)
        AvatarStack(friends: friends, diameter: 36, type: .avatarSmall)
    }
}
