//
//  WBCircleButton.swift
//  wristband
//
//  The round 44pt icon button used in screen headers (design/v8).
//

import SwiftUI

struct WBCircleButton: View {

    let title: LocalizedStringKey
    let systemImage: String
    /// White over a show's colour, Fill on a plain page.
    var background: Color = .wbFill
    let action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String, background: Color = .wbFill, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.background = background
        self.action = action
    }

    var body: some View {
        Button(action: action) { WBCircleIcon(systemImage: systemImage, background: background) }
            .buttonStyle(.wbPress)
            .accessibilityLabel(title)
    }
}

/// The look alone, for menus, links and share buttons.
struct WBCircleIcon: View {
    let systemImage: String
    var background: Color = .wbFill

    var body: some View {
        Image(systemName: systemImage)
            .wbType(.groupTitle)
            .contentTransition(.symbolEffect(.replace))
            .foregroundStyle(Color.wbInk)
            .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
            .background(background, in: .circle)
            .contentShape(.circle)
    }
}

/// One choice in a row of filters: ink when it's on.
struct WBChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .wbType(.pillLabel)
                .foregroundStyle(isOn ? Color.wbPaper : Color.wbInk)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: Spacing.touchTarget)
                .background(isOn ? Color.wbInk : Color.wbFill, in: .capsule)
                .wbAnimation(Motion.standard, value: isOn)
        }
        .buttonStyle(.wbPress)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

#Preview("Header controls") {
    HStack {
        WBCircleButton("Settings", systemImage: "gearshape") {}
        WBChip(title: "All time", isOn: true) {}
        WBChip(title: "Festivals", isOn: false) {}
    }
    .padding(Spacing.lg)
}
