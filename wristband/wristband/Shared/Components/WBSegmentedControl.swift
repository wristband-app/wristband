//
//  WBSegmentedControl.swift
//  wristband
//
//  Fill-track segmented control (V4Profile "Year / Venue / Score"). The selected segment
//  is a paper pill that slides via matchedGeometryEffect. The control does not animate on
//  its own: wrap the binding write in `withAnimation(Motion.resolved(...))`.
//

import SwiftUI

struct WBSegmentedControl<Option: Hashable & Identifiable>: View {

    @Binding var selection: Option
    let options: [Option]
    let title: (Option) -> String
    let accessibilityLabel: String

    @Namespace private var pillNamespace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // V4Profile line 36: gap 2px. AX sizes stack the segments so titles wrap on whole words.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 2))
            : AnyLayout(HStackLayout(spacing: 2))
        return layout {
            ForEach(options) { option in
                segment(option)
            }
        }
        .padding(2) // V4Profile line 36: padding 2px
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous).fill(Color.wbFill))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func segment(_ option: Option) -> some View {
        let isSelected = option == selection
        return Button {
            selection = option
        } label: {
            Text(title(option))
                .wbType(isSelected ? .controlLabel : .meta)
                .foregroundStyle(isSelected ? Color.wbInk : Color.wbInkMuted)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .center : .leading)
                .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous) // V4Profile: selected radius 8
                            .fill(Color.wbPaper)
                            .shadow(color: Color.wbInk.opacity(0.14), radius: 3, y: 1) // V4Profile: soft shadow
                            .matchedGeometryEffect(id: "selectedPill", in: pillNamespace)
                    }
                }
                // Pad the hit area to 44pt (32 + 6 each side) without growing the 36pt track.
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .padding(.vertical, -6)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("WBSegmentedControl") {
    @Previewable @State var grouping: WristbandGrouping = .year
    WBSegmentedControl(
        selection: $grouping.animation(Motion.standard),
        options: WristbandGrouping.allCases,
        title: \.title,
        accessibilityLabel: "Group wristbands by"
    )
    .frame(width: 190)
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("WBSegmentedControl · AX5") {
    @Previewable @State var grouping: WristbandGrouping = .venue
    WBSegmentedControl(
        selection: $grouping,
        options: WristbandGrouping.allCases,
        title: \.title,
        accessibilityLabel: "Group wristbands by"
    )
    .frame(width: 362)
    .padding(Spacing.lg)
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("WBSegmentedControl · AX5, long titles") {
    @Previewable @State var scope: LineupScope = .allCases.last!
    WBSegmentedControl(
        selection: $scope,
        options: LineupScope.allCases,
        title: \.title,
        accessibilityLabel: "Time range"
    )
    .frame(width: 362)
    .padding(Spacing.lg)
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}
