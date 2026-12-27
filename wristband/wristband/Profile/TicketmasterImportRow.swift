//
//  TicketmasterImportRow.swift
//  wristband
//
//  Inert Ticketmaster import row (V4Profile lines 47-51). Static content, not a button:
//  "Soon" is a label, so there is no dead control. It stays quiet (Fill and Ink) until the
//  import exists; Ticketmaster blue is for the live version.
//

import SwiftUI

struct TicketmasterImportRow: View {

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Image(systemName: "ticket")
                .font(.wbTitle) // renders about 24pt at default size
            VStack(alignment: .leading, spacing: 0) {
                Text("Import from Ticketmaster")
                    .wbType(.importTitle)
                Text("Pull past shows from your ticket history")
                    .wbType(.finePrint)
                    .foregroundStyle(Color.wbInkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("Soon")
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
        }
        .foregroundStyle(Color.wbInk)
        .padding(.leading, 14) // V4Profile line 47: padding 0 12px 0 14px
        .padding(.trailing, 14)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading) // V4Profile: height 60px
        .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Color.wbFill))
        .padding(.top, Spacing.md) // V4Profile line 47: margin-top 16px
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Import from Ticketmaster. Not available yet.")
    }
}

#Preview("TicketmasterImportRow") {
    TicketmasterImportRow()
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("TicketmasterImportRow · AX5") {
    TicketmasterImportRow()
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
