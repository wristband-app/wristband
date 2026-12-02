//
//  FeedSearchEntry.swift
//  wristband
//
//  Search-bar lookalike on the Feed (V4Home). A button, not a text field: it opens the
//  Search sheet. Feed-only; promote to Shared if a second screen needs it.
//

import SwiftUI

struct FeedSearchEntry: View {

    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)
                Text("Shows, artists, venues, people")
                    .wbType(.introBody)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.field, style: .continuous).fill(Color.wbFill))
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel("Search shows, artists, venues, people")
    }
}

#Preview("FeedSearchEntry") {
    FeedSearchEntry {}
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FeedSearchEntry · AX5") {
    FeedSearchEntry {}
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
