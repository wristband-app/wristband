//
//  WBSegmentedControl.swift
//  wristband
//
//  Fill-track segmented control (v8 Stack "Shows / Ranked"). The selected segment
//  is a paper pill that slides via matchedGeometryEffect. The control does not animate on
//  its own: wrap the binding write in `withAnimation(Motion.resolved(...))`.
//

import SwiftUI

struct WBSegmentedControl<Option: Hashable & Identifiable>: View {

    @Binding var selection: Option
    let options: [Option]
    let title: (Option) -> String
    /// A step darker on a page that is already Fill.
    var trackColor: Color = .wbFill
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
        .padding(4) // v8 Stack
        .background(trackColor, in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func segment(_ option: Option) -> some View {
        let isSelected = option == selection
        return Button {
            selection = option
        } label: {
            Text(title(option))
                .wbType(.wideButtonLabel)
                .foregroundStyle(isSelected ? Color.wbInk : Color.wbInkMuted)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .center : .leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.wbPaper)
                            .shadow(color: Color.wbInk.opacity(0.08), radius: 4, y: 2)
                            .matchedGeometryEffect(id: "selectedPill", in: pillNamespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("WBSegmentedControl") {
    @Previewable @State var section: StackSection = .shows
    WBSegmentedControl(
        selection: $section.animation(Motion.standard),
        options: StackSection.allCases,
        title: \.rawValue,
        accessibilityLabel: "Your shows"
    )
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("WBSegmentedControl · AX5") {
    @Previewable @State var section: StackSection = .ranked
    WBSegmentedControl(
        selection: $section,
        options: StackSection.allCases,
        title: \.rawValue,
        accessibilityLabel: "Your shows"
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
