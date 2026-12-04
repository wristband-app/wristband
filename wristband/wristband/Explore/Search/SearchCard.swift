//
//  SearchCard.swift
//  wristband
//
//  The floating card under the search bar (design/v7/search/V7SearchSuggest.dc.html "panelStyle"): paper,
//  radius 20, the bar's shadow, at most 420 pt tall. It is an overlay, never part of the top band, so it can't
//  change the band's height or move the map. `SearchCardLayout` is pure, so the placement is tested.
//

import SwiftUI

enum SearchCardLayout {

    /// V7Search panelStyle max-height 420.
    static let cap: CGFloat = 420
    /// The bar's bottom edge to the card's top (reference: bar bottom 102, card top 114).
    static let gap = Spacing.sm
    /// Card margin: 4 pt wider than the 20 pt bar on each side, as in the reference.
    static let sideInset = Spacing.md
    /// Never more than 3/4 of the space below its top, so landscape keeps some map.
    static let maxFraction: CGFloat = 0.75

    /// From the top of the Explore content to the card's top edge.
    static func top(barHeight: CGFloat) -> CGFloat {
        ExploreSearchBand.verticalPadding + barHeight + gap
    }

    /// The tallest the card may be: at most `cap`, at most `maxFraction` of the space below `top`, stopping
    /// `Spacing.sm` above the keyboard, and never under one row.
    static func maxHeight(top: CGFloat, availableHeight: CGFloat, keyboardLift: CGFloat) -> CGFloat {
        max(Spacing.touchTarget, min(cap, (availableHeight - top) * maxFraction, availableHeight - keyboardLift - top - Spacing.sm))
    }
}

struct SearchCard<Content: View>: View {

    let maxHeight: CGFloat
    @ViewBuilder let content: Content

    @State private var contentHeight: CGFloat = Spacing.touchTarget

    // V7Search panelStyle: radius 20 (`Radius.shareTile` has the same value but means something else).
    static var cornerRadius: CGFloat { 20 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        // Hugs short content (measured), scrolls longer content inside the height cap. ViewThatFits would
        // pick the scrolling variant and fill the whole cap, leaving the rows floating in a tall card.
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // Scrolling must not close the keyboard: that would close the typeahead card with it.
        .scrollDismissesKeyboard(.never)
        // The scroll view must not extend into the keyboard's safe area: it then drew a strip past the rounded edge.
        .ignoresSafeArea(.keyboard)
        .frame(height: min(contentHeight, maxHeight))
        .clipShape(shape)
        .background(
            shape
                .fill(Color.wbPaper)
                .shadow(color: Color.wbInk.opacity(SearchBar.shadowOpacity), radius: SearchBar.shadowRadius, y: SearchBar.shadowY)
                .shadow(color: Color.wbInk.opacity(SearchBar.contactShadowOpacity), radius: SearchBar.contactShadowRadius, y: SearchBar.contactShadowY)
        )
        .clipShape(shape)
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
#Preview("SearchCard · short") {
    SearchCard(maxHeight: SearchCardLayout.cap) {
        Text("Short content").wbType(.introBody).padding(Spacing.md).frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, SearchCardLayout.sideInset)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.wbFill)
}

#Preview("SearchCard · long, scrolls") {
    SearchCard(maxHeight: 240) {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(0..<20, id: \.self) { Text("Row \($0)").wbType(.introBody) }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, SearchCardLayout.sideInset)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.wbFill)
}
#endif
