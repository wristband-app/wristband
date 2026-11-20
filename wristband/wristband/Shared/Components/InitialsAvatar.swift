//
//  InitialsAvatar.swift
//  wristband
//
//  Pastel initials avatar (tokens.md "Avatar pastels"). The pair is picked by a stable
//  hash of the user id so a person keeps their colour across launches and screens.
//

import SwiftUI

struct InitialsAvatar: View {

    let initial: String
    let seed: UUID
    let diameter: CGFloat
    var type: WBType = .profileName

    private static let backgrounds: [Color] = [.wbAvatar1, .wbAvatar2, .wbAvatar3, .wbAvatar4]
    private static let foregrounds: [Color] = [.wbAvatarInk1, .wbAvatarInk2, .wbAvatarInk3, .wbAvatarInk4]

    /// Sum of the UUID's 16 bytes modulo 4. Never `hashValue`, which changes per launch.
    static func paletteIndex(for id: UUID) -> Int {
        withUnsafeBytes(of: id.uuid) { $0.reduce(0) { $0 + Int($1) } } % backgrounds.count
    }

    var body: some View {
        let index = Self.paletteIndex(for: seed)
        Text(initial)
            .wbType(type)
            // The glyph sits in a fixed circle, so it stops growing before it would overflow.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(Self.foregrounds[index])
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Self.backgrounds[index]))
            .accessibilityHidden(true)
    }
}

#Preview("InitialsAvatar · four palettes") {
    HStack(spacing: Spacing.md) {
        ForEach(["J", "É", "S", "M"], id: \.self) { initial in
            InitialsAvatar(initial: initial, seed: UUID(), diameter: 68)
        }
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}
