//
//  SearchCard.swift
//  wristband
//
//  The floating card under the search bar (design/v7/search/V7SearchSuggest.dc.html "panelStyle"): paper,
//  radius 20, the bar's shadow, at most 420 pt tall (560 pt at accessibility sizes). It is an overlay, never part of the top band, so it can't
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
    /// Without the keyboard: never more than 3/4 of the space below its top, so landscape keeps some map.
    static let maxFraction: CGFloat = 0.75
    /// At accessibility sizes the rows are tall, so 420 pt shows about one hit. The card may grow to this and to
    /// `accessibilityMaxFraction` of the space below it, which still leaves the map visible below the card.
    static let accessibilityCap: CGFloat = 560
    static let accessibilityMaxFraction: CGFloat = 0.85

    /// From the top of the Explore content to the card's top edge.
    static func top(barHeight: CGFloat) -> CGFloat {
        ExploreSearchBand.verticalPadding + barHeight + gap
    }

    /// The tallest the card may be, from the card's top and the bottom of the space it may use, all in one coordinate
    /// space (global). With the keyboard up the card stops `Spacing.sm` above it, however Explore reacted to the
    /// keyboard (it can resize or stay put). Without it, at most `maxFraction` of the space below the card, so
    /// landscape keeps some map. Never more than `cap` (560 pt / 85% at accessibility sizes), never under one row.
    static func maxHeight(cardTop: CGFloat, regionBottom: CGFloat, keyboardTop: CGFloat?, isAccessibilitySize: Bool = false) -> CGFloat {
        let limit: CGFloat
        if let keyboardTop {
            limit = min(regionBottom, keyboardTop - Spacing.sm) - cardTop
        } else {
            limit = (regionBottom - cardTop) * (isAccessibilitySize ? accessibilityMaxFraction : maxFraction)
        }
        return max(Spacing.touchTarget, min(isAccessibilitySize ? accessibilityCap : cap, limit))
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
        // The scroll view must not take the keyboard's safe area into its own frame.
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
