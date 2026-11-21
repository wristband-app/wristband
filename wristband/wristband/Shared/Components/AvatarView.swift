//
//  AvatarView.swift
//  wristband
//
//  F9-02c: a person's photo over their initials avatar. The initials are the loading,
//  failure and no-photo state, so there is no spinner and nothing animates.
//

import SwiftUI

struct AvatarView: View {

    let url: URL?
    let initial: String
    let seed: UUID
    let diameter: CGFloat
    var type: WBType = .profileName

    var body: some View {
        InitialsAvatar(initial: initial, seed: seed, diameter: diameter, type: type)
            .overlay {
                if let url {
                    AsyncImage(url: url) { phase in
                        phase.image?.resizable().scaledToFill()
                    }
                }
            }
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

#if DEBUG
private enum AvatarPreviewURL {
    /// A local file stands in for the public Storage URL.
    static let local: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-preview.png")
        try? PreviewImage.sample.pngData()?.write(to: url)
        return url
    }()
    /// Never resolves to an image, so the initials stay (the failure state; loading looks the same).
    static let failing = URL(string: "https://invalid.invalid/avatar.jpg")
}

#Preview("AvatarView · nil, failed, loaded") {
    HStack(spacing: Spacing.md) {
        AvatarView(url: nil, initial: "J", seed: UUID(), diameter: 68)
        AvatarView(url: AvatarPreviewURL.failing, initial: "M", seed: UUID(), diameter: 68)
        AvatarView(url: AvatarPreviewURL.local, initial: "S", seed: UUID(), diameter: 68)
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("AvatarView · sizes") {
    HStack(spacing: Spacing.md) {
        AvatarView(url: AvatarPreviewURL.local, initial: "S", seed: UUID(), diameter: 36, type: .avatarSmall)
        AvatarView(url: AvatarPreviewURL.local, initial: "S", seed: UUID(), diameter: 40, type: .profileCount)
        AvatarView(url: AvatarPreviewURL.local, initial: "S", seed: UUID(), diameter: 68)
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}
#endif
