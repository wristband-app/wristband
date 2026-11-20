//
//  FeedEmptyStateView.swift
//  wristband
//
//  New account: nothing collected (V4States lines 26-28). The dashed outline is an empty
//  slot, decoration only; it is not a wristband and does not go through WristbandView.
//

import SwiftUI

struct FeedEmptyStateView: View {

    let onLogFirstShow: () -> Void

    // V4States line 26: margin 0 10px 26px, rotate(-4deg), 56px high, 1.5px dashed.
    private static let slotHeight: CGFloat = 56
    private static let slotInset: CGFloat = 10
    private static let slotGap: CGFloat = 26
    private static let slotRotation = Angle.degrees(-4)
    private static let slotDash: [CGFloat] = [6, 4]
    private static let buttonGap: CGFloat = 10 // V4States line 28: gap 10px

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .strokeBorder(Color.wbDashedStroke, style: StrokeStyle(lineWidth: 1.5, dash: Self.slotDash))
                .frame(height: Self.slotHeight)
                .padding(.horizontal, Self.slotInset)
                .rotationEffect(Self.slotRotation)
                .padding(.bottom, Self.slotGap)
                .accessibilityHidden(true)
            Text("Your first wristband\nis one show away.")
                .wbType(.emptyTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Text("Log a show you've been to, or bring your history in from Ticketmaster.")
                .wbType(.body)
                .foregroundStyle(Color.wbInkMuted)
                .padding(.top, Spacing.xs)
            VStack(spacing: Self.buttonGap) {
                Button("Log your first show", action: onLogFirstShow)
                    .buttonStyle(.wbInk)
                // Inert until the Ticketmaster import ticket, as on Profile.
                Button("Import from Ticketmaster") {}
                    .buttonStyle(.wbFill)
                    .accessibilityLabel("Import from Ticketmaster. Not available yet.")
            }
            .padding(.top, 22) // V4States line 28: margin-top 22px
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("FeedEmptyStateView") {
    FeedEmptyStateView {}
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FeedEmptyStateView · AX5") {
    ScrollView { FeedEmptyStateView {}.padding(.horizontal, Spacing.lg) }
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
