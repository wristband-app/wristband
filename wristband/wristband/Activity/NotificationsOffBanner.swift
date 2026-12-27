//
//  NotificationsOffBanner.swift
//  wristband
//
//  "Hear when a friend was at your show" (F7-04). Design: design/v8/Activity.dc.html. Shown only when
//  iOS reports notifications denied and it was not dismissed.
//

import SwiftUI

struct NotificationsOffBanner: View {

    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Hear when a friend was at your show")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
            Text("Notifications are off for wristband in iOS Settings.")
                .wbType(.profileHandle)
                .foregroundStyle(Color.wbInkMuted)
            buttons
                .padding(.top, Spacing.xxs)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous).fill(Color.wbFill))
        .accessibilityElement(children: .contain)
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            Button("Turn on", action: onOpenSettings)
                .buttonStyle(WBPillButtonStyle(.paper))
                .accessibilityHint("Opens iOS Settings")
            Button("Not now", action: onDismiss)
                .buttonStyle(.wbTextInk)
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
