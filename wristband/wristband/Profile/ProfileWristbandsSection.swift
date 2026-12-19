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
    let zoomNamespace: Namespace.ID
    let onOpen: (ProfileWristband) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    // V4Profile line 55 at the default text size.
    @ScaledMetric(relativeTo: .subheadline) private var groupingWidth: CGFloat = 190
    @State private var openSwipeID: UUID?

    // Swipe-to-remove covers every individually visible band; a collapsed stack stands for
    // N wristbands, so it isn't swipeable until it is open.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(viewModel.groups) { group in
                    WristbandGroupView(
                        group: group,
                        isExpanded: viewModel.isExpanded(group.id),
                        openRowID: $openSwipeID,
                        restoredID: viewModel.restoredID,
                        zoomNamespace: zoomNamespace,
                        onToggle: { closeOpenRowOr { toggle(group.id) } },
                        onOpen: open,
                        onRemove: { viewModel.remove($0) }
                    )
                    .transition(groupTransition(group))
                }
            }
            .wbAnimation(Motion.standard, value: viewModel.groups)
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
        ViewThatFits(in: .horizontal) {
            if !dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 0) {
                    title.fixedSize()
                    Spacer(minLength: Spacing.xs)
                    control.frame(width: groupingWidth)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title
                control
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

    /// A whole single-item group that comes back (Undo or a failed delete) slides in; every
    /// other group change cross-fades.
    private func groupTransition(_ group: WristbandGroup) -> AnyTransition {
        group.items.contains { $0.id == viewModel.restoredID }
            ? .asymmetric(insertion: WristbandGroupView.restoreTransition(reduceMotion: reduceMotion), removal: .opacity)
            : .opacity
    }

    /// A swiped-open row closes first; navigation only happens from a closed section (iOS Mail behaviour).
    private func open(_ item: ProfileWristband) {
        closeOpenRowOr { onOpen(item) }
    }

    private func closeOpenRowOr(_ action: () -> Void) {
        if openSwipeID != nil { openSwipeID = nil } else { action() }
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
    @Binding var openRowID: UUID?
    let restoredID: UUID?
    let zoomNamespace: Namespace.ID
    let onToggle: () -> Void
    let onOpen: (ProfileWristband) -> Void
    let onRemove: (UUID) -> Void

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
                    // Collapsed stacks aren't swipeable; once open the top band is a row like the others.
                    SwipeToDeleteRow(id: top.id, openID: $openRowID, isEnabled: isExpanded, onDelete: { onRemove(top.id) }) {
                        stackButton(top)
                    }
                    .id(top.id) // resets swipe state when the top band changes
                    .transition(restoreOrFade(top.id))
                    if isExpanded {
                        let rest = Array(group.items.enumerated().dropFirst())
                        ForEach(rest, id: \.element.id) { index, item in
                            SwipeToDeleteRow(id: item.id, openID: $openRowID, onDelete: { onRemove(item.id) }) {
                                rowButton(item)
                            }
                            .zIndex(Double(-index))
                            .transition(item.id == restoredID ? restoreOrFan(index: index) : fan(index: index))
                        }
                    }
                } else {
                    SwipeToDeleteRow(id: top.id, openID: $openRowID, onDelete: { onRemove(top.id) }) {
                        rowButton(top)
                    }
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

    /// Collapsed: expands the stack. Expanded: the top band is a row like the others and opens
    /// detail; the group header collapses.
    @ViewBuilder
    private func stackButton(_ top: ProfileWristband) -> some View {
        if isExpanded {
            rowButton(top, wristband: { WristbandStackView(wristband: top.wristband, moreCount: 0) })
        } else {
            Button(action: onToggle) {
                WristbandStackView(wristband: top.wristband, moreCount: group.items.count - 1)
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("Open \(group.title), \(group.items.count) wristbands")
            .accessibilityValue("Collapsed")
            .accessibilityHint("Shows or hides these wristbands")
        }
    }

    /// The tap target for one wristband. The zoom source sits on the label so the zoom starts from the band.
    private func rowButton(_ item: ProfileWristband) -> some View {
        rowButton(item, wristband: { ProfileWristbandRow(item: item) })
    }

    private func rowButton<Label: View>(_ item: ProfileWristband, @ViewBuilder wristband: () -> Label) -> some View {
        Button { onOpen(item) } label: {
            wristband().matchedTransitionSource(id: item.id, in: zoomNamespace)
        }
        .buttonStyle(.wbPress)
        .accessibilityHint("Opens this wristband")
    }

    // MARK: Restore

    /// Leave the way you came: the band left to the leading edge and returns from it.
    static func restoreTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity)
    }

    private func restoreOrFade(_ id: UUID) -> AnyTransition {
        id == restoredID
            ? .asymmetric(insertion: Self.restoreTransition(reduceMotion: reduceMotion), removal: .opacity)
            : .opacity
    }

    /// Only the insertion half differs, so a stale `restoredID` never changes how a row leaves.
    private func restoreOrFan(index: Int) -> AnyTransition {
        .asymmetric(
            insertion: Self.restoreTransition(reduceMotion: reduceMotion),
            removal: fan(index: index)
        )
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

/// One wristband row. The tap target and zoom source around it live in `WristbandGroupView`.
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
        deleter: PreviewWristbandDeleter(),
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
    var removesFirst = false
    @State private var model: ProfileViewModel?
    @Namespace private var zoomNamespace

    var body: some View {
        ScrollView {
            if let model {
                ProfileWristbandsSection(viewModel: model, zoomNamespace: zoomNamespace, onOpen: { _ in })
                    .padding(.horizontal, Spacing.lg)
            }
        }
        .background(Color.wbPaper)
        .wbToast(Binding(get: { model?.toast }, set: { model?.toast = $0 }))
        .task {
            let loaded = await loadedModel(grouping: grouping, expand: expand)
            model = loaded
            if removesFirst, let first = loaded.wristbands.first { loaded.remove(first.id) }
        }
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
#Preview("Section · removing") { SectionPreview(grouping: .year, removesFirst: true) }
#Preview("ProfileEmptyWristbands") {
    ProfileEmptyWristbands(onLogShow: {})
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbPaper)
}
#endif
