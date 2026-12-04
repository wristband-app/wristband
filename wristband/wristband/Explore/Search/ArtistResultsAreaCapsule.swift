//
//  ArtistResultsAreaCapsule.swift
//  wristband
//
//  "N more dates outside this area" (V7SearchResults): a paper capsule with the search bar's shadow. Tapping it
//  zooms out to every date. It is an overlay under the bar, so it never changes the band's height or the camera.
//

import SwiftUI

struct ArtistResultsAreaCapsule: View {

    let count: Int
    let action: () -> Void

    private var title: String { "\(count) more \(count == 1 ? "date" : "dates") outside this area" }

    var body: some View {
        Button(action: action) {
            Text(title)
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .padding(.horizontal, Spacing.sm)
                .frame(minHeight: WBPillButtonStyle.visualHeight)
                .background(Capsule().fill(Color.wbPaper))
                .shadow(color: Color.wbInk.opacity(SearchBar.shadowOpacity), radius: SearchBar.shadowRadius, y: SearchBar.shadowY)
                .shadow(color: Color.wbInk.opacity(SearchBar.contactShadowOpacity), radius: SearchBar.contactShadowRadius, y: SearchBar.contactShadowY)
                .padding(.vertical, (Spacing.touchTarget - WBPillButtonStyle.visualHeight) / 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityHint("Zooms out to show every date")
    }
}

#if DEBUG
#Preview("Capsule") {
    VStack(spacing: Spacing.md) {
        ArtistResultsAreaCapsule(count: 4, action: {})
        ArtistResultsAreaCapsule(count: 1, action: {})
    }
    .padding().background(Color.wbFill)
}

#Preview("Capsule · AX3") {
    ArtistResultsAreaCapsule(count: 4, action: {})
        .padding().background(Color.wbFill)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
