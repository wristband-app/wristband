//
//  ProfileWristbandsSection.swift
//  wristband
//
//  The "Wristbands" section (V4Profile lines 53-70 and V4Motion "Open a stack"):
//  title + Year/Venue/Score control, then one WristbandGroupView per group. Groups with
//  two or more wristbands collapse into a stack; opening it fans rows 2...n down from
//  behind the top band, 40ms apart. This is a plain VStack, not a List, because List
//  ignores custom row transitions.
//

import SwiftUI

// MARK: - Section

struct ProfileWristbandsSection: View {

    @Bindable var viewModel: ProfileViewModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    // Note for F4-04: in groups of 2 or more the top band is drawn by WristbandStackView,
    // not ProfileWristbandRow, so swipe-to-remove must cover that band too.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(viewModel.groups) { group in
                    WristbandGroupView(
                        group: group,
                        isExpanded: viewModel.isExpanded(group.id),
                        onToggle: { toggle(group.id) }
                    )
                    .transition(.opacity)
                }
            }
            .padding(.top, Spacing.xxs)
        }
        .padding(.top, 26) // V4Profile line 53: margin-top 26px
    }

    @ViewBuilder
    private var titleRow: some View {
        let title = Text("Wristbands")
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
            .accessibilityAddTraits(.isHeader)
        let control = WBSegmentedControl(
            selection: groupingBinding,
            options: WristbandGrouping.allCases,
            title: \.title,
            accessibilityLabel: "Group wristbands by"
        )
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title
                control
            }
        } else {
            HStack {
                title
                Spacer(minLength: Spacing.xs)
                control.frame(width: 190) // V4Profile line 55: width 190px
            }
        }
    }

    private var groupingBinding: Binding<WristbandGrouping> {
        Binding(
            get: { viewModel.grouping },
            set: { newValue in
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                    viewModel.grouping = newValue
                }
            }
        )
    }

    private func toggle(_ groupID: String) {
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            viewModel.toggle(groupID)
        }
    }
}

// MARK: - Group

struct WristbandGroupView: View {

    let group: WristbandGroup
    let isExpanded: Bool
    let onToggle: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    /// One row plus the 8pt gap, so rows start exactly behind the top band.
    @ScaledMetric(relativeTo: .subheadline) private var rowPitch: CGFloat = 64

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    private var isStack: Bool { group.items.count > 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            header
            if let top = group.items.first {
                if isStack {
                    stackButton(top)
                    if isExpanded {
                        let rest = Array(group.items.enumerated().dropFirst())
                        ForEach(rest, id: \.element.id) { index, item in
                            ProfileWristbandRow(item: item)
                                .zIndex(Double(-index))
                                .transition(fan(index: index))
                        }
                    }
                } else {
                    ProfileWristbandRow(item: top)
                }
            }
        }
        // Light impact on open only; collapsing is silent.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: isExpanded) { _, opened in opened }
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        if isStack {
            Button(action: onToggle) {
                headerContent(showsChevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(group.spokenSummary)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows or hides these wristbands")
        } else {
            headerContent(showsChevron: false)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func headerContent(showsChevron: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
        return HStack(spacing: 10) { // V4Profile line 60: gap 10px
            layout {
                Text(group.title)
                    .wbType(.groupTitle)
                    .foregroundStyle(Color.wbInk)
                Text(group.subtitle)
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(.wbCaption.weight(.bold))
                    .foregroundStyle(Color.wbSecondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44, alignment: .leading)
        .padding(.top, 10) // V4Profile line 60: padding 10px 0 0
        .contentShape(Rectangle())
    }

    // MARK: Stack

    private func stackButton(_ top: ProfileWristband) -> some View {
        Button(action: onToggle) {
            WristbandStackView(wristband: top.wristband, moreCount: isExpanded ? 0 : group.items.count - 1)
        }
        .buttonStyle(.wbPress)
        .accessibilityLabel(
            isExpanded
                ? WristbandAccessibilityLabel.label(for: top.wristband, variant: .yours)
                : "Open \(group.title), \(group.items.count) wristbands"
        )
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint("Shows or hides these wristbands")
    }

    // MARK: Fan

    /// Rows start behind the top band and slide down, each 40ms after the previous.
    /// Under Reduce Motion they cross-fade with no offset and no stagger.
    private func fan(index: Int) -> AnyTransition {
        guard !reduceMotion else {
            return AnyTransition.opacity.animation(Motion.reduced)
        }
        func slide(expanding: Bool) -> AnyTransition {
            let delay = FanStagger.delay(index: index, count: group.items.count, expanding: expanding)
            return AnyTransition.offset(y: -CGFloat(index) * rowPitch)
                .combined(with: .opacity)
                .animation(Motion.standard.delay(delay))
        }
        return .asymmetric(insertion: slide(expanding: true), removal: slide(expanding: false))
    }
}

// MARK: - Row

/// One wristband row. Kept as its own struct so swipe-to-remove (F4-04) and the detail
/// push (F5-02) can wrap it in a single place.
struct ProfileWristbandRow: View {
    let item: ProfileWristband

    var body: some View {
        WristbandView(wristband: item.wristband, size: .row, variant: .yours)
    }
}

// MARK: - Empty

struct ProfileEmptyWristbands: View {

    let onLogShow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("No wristbands yet")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Text("Your first wristband is one show away. Log a show you've been to.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
            // Ink, not orange: it opens Search; it doesn't make a wristband.
            Button("Log a show", action: onLogShow)
                .buttonStyle(.wbInk)
                .padding(.top, Spacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.md)
    }
}

// MARK: - Previews

#if DEBUG
@MainActor
private func loadedModel(grouping: WristbandGrouping = .year, expand: Bool = false) async -> ProfileViewModel {
    let model = ProfileViewModel(
        reader: PreviewProfileReader(),
        calendar: Calendar(identifier: .gregorian)
    )
    await model.load()
    model.grouping = grouping
    if expand, let first = model.groups.first(where: { $0.items.count > 1 }) { model.toggle(first.id) }
    return model
}

private struct SectionPreview: View {
    let grouping: WristbandGrouping
    var expand = false
    @State private var model: ProfileViewModel?

    var body: some View {
        ScrollView {
            if let model {
                ProfileWristbandsSection(viewModel: model)
                    .padding(.horizontal, Spacing.lg)
            }
        }
        .background(Color.wbPaper)
        .task { model = await loadedModel(grouping: grouping, expand: expand) }
    }
}

#Preview("Section · Year") { SectionPreview(grouping: .year) }
#Preview("Section · Year, expanded") { SectionPreview(grouping: .year, expand: true) }
#Preview("Section · Venue") { SectionPreview(grouping: .venue) }
#Preview("Section · Score") { SectionPreview(grouping: .score) }
#Preview("Section · AX5") {
    SectionPreview(grouping: .year, expand: true).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Section · Reduce Motion") {
    SectionPreview(grouping: .year, expand: true).environment(\.wbReduceMotion, true)
}
#Preview("ProfileEmptyWristbands") {
    ProfileEmptyWristbands(onLogShow: {})
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}
#endif
