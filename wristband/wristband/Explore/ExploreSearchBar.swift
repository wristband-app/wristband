//
//  ExploreSearchBar.swift
//  wristband
//
//  The search bar pinned at the top of Explore (V6Explore; #145 moved it here from Feed). A button
//  that looks like a field: it opens the app search. Over the map it sits on paper with a soft shadow.
//

import SwiftUI

struct ExploreSearchBar: View {

    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Same soft shadow as the EventPin label (ink 0.18 / r3 / y2).
    private static let shadowOpacity = 0.18
    private static let shadowRadius: CGFloat = 3
    private static let shadowY: CGFloat = 2

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)
                Text("Artists, venues, festivals")
                    .wbType(.introBody)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .fill(Color.wbPaper)
                    .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel("Search artists, venues, festivals")
    }
}

#Preview("ExploreSearchBar") {
    ExploreSearchBar {}
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xl)
        .background(Color.wbFill)
}

#Preview("ExploreSearchBar · AX5") {
    ExploreSearchBar {}
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xl)
        .background(Color.wbFill)
        .environment(\.dynamicTypeSize, .accessibility5)
}
