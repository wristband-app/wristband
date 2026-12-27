//
//  TasteCardsView.swift
//  wristband
//
//  "Your taste" insight cards (V4Profile lines 42-45). Horizontal row of 136pt cards that
//  escapes the page margin; vertical full-width cards at accessibility sizes.
//

import SwiftUI

struct TasteCardsView: View {

    let cards: [TasteCard]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { // V4Profile line 42: margin-top 10px
            Text("Your taste")
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityAddTraits(.isHeader)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Spacing.xs) {
                    ForEach(cards) { item in card(item, width: nil) }
                }
            } else if cards.count <= 2 {
                // Too few to scroll: share the row instead of leaving a gap.
                HStack(spacing: Spacing.xs) {
                    ForEach(cards) { item in card(item, width: nil) }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.xs) {
                        ForEach(cards) { item in card(item, width: 136) } // V4Profile line 43: flex 0 0 136px
                    }
                }
                // Escape the page's 20pt margin so cards scroll edge to edge (V4Profile: margin 0 -20px).
                .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
                .padding(.horizontal, -Spacing.lg)
            }
        }
        .padding(.top, 22) // V4Profile line 41: margin-top 22px
    }

    private func card(_ card: TasteCard, width: CGFloat?) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) {
            Text(card.label)
                .wbType(.tasteLabel)
                .foregroundStyle(Color.wbSecondary)
            Text(card.value)
                .wbType(.tasteValue)
                .foregroundStyle(Color.wbInk)
                .lineLimit(isLarge ? nil : 1)
                .padding(.top, 6) // V4Profile line 43: margin-top 6px
            Text(card.detail)
                .wbType(.finePrint)
                .foregroundStyle(Color.wbInkMuted)
                .lineLimit(isLarge ? nil : 1)
        }
        .padding(Spacing.sm)
        .frame(width: width, alignment: .leading)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Color.wbFill))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(card.label): \(card.value), \(card.detail)")
    }
}

#if DEBUG
private let previewCards = ProfileInsights.tasteCards(
    ProfileFixtures.wristbands(),
    calendar: Calendar(identifier: .gregorian),
    locale: Locale(identifier: "en_US_POSIX")
)

#Preview("TasteCardsView") {
    TasteCardsView(cards: previewCards)
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("TasteCardsView · AX5") {
    TasteCardsView(cards: previewCards)
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
