//
//  NotificationsOffBanner.swift
//  wristband
//
//  "Notifications are off" (F7-04). Design: design/v4/screens/V4States.dc.html, "Permission denied:
//  notifications". Shown only when iOS reports notifications denied and it was not dismissed.
//

import SwiftUI

struct NotificationsOffBanner: View {

    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let padding: CGFloat = 14 // V4States: banner padding 14px

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Notifications are off")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
            Text("You'll still see everything here. To be told when a friend was at your show, turn them on in iOS Settings.")
                .wbType(.profileHandle)
                .foregroundStyle(Color.wbInkMuted)
            buttons
                .padding(.top, Spacing.xxs)
        }
        .padding(Self.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous).fill(Color.wbFill))
        .accessibilityElement(children: .contain)
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            Button("Open Settings", action: onOpenSettings)
                .buttonStyle(WBPillButtonStyle(.ink))
            Button("Dismiss", action: onDismiss)
                .buttonStyle(WBPillButtonStyle(.paper))
        }
    }
}

#if DEBUG
#Preview("NotificationsOffBanner") {
    NotificationsOffBanner(onOpenSettings: {}, onDismiss: {})
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("NotificationsOffBanner · AX5") {
    ScrollView {
        NotificationsOffBanner(onOpenSettings: {}, onDismiss: {}).padding(Spacing.lg)
    }
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
