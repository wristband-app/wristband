//
//  ExploreDatePickerSheet.swift
//  wristband
//
//  The Explore date sheet (issues #170, #173): past days can be picked to see past events. Shortcuts (Any date, Today, This weekend) and a one-month calendar
//  where a first tap picks the start day and a second tap the end day. Every choice applies at once, so
//  Done and swiping down never discard anything. A small grid rather than `MultiDatePicker`, which selects
//  an unordered set of days and can't express a range.
//

import SwiftUI

struct ExploreDatePickerSheet: View {

    let viewModel: ExploreViewModel

    @Environment(\.dismiss) private var dismiss
    /// The start day of a range being picked; nil when the next tap starts a new one.
    @State private var anchor: ExploreDay?
    /// The first day of the month shown. One-time seed from the current selection, then the user's paging.
    @State private var month: ExploreDay

    private static let columnCount = 7
    private static let todayRingWidth: CGFloat = 1
    private static let largestGridTextSize = DynamicTypeSize.accessibility2

    init(viewModel: ExploreViewModel) {
        self.viewModel = viewModel
        let seed = viewModel.filters.dates?.start ?? viewModel.today
        _month = State(initialValue: ExploreDay(year: seed.year, month: seed.month, day: 1))
    }

    private var calendar: Calendar { viewModel.calendar }
    private var selection: ExploreDateRange? { viewModel.filters.dates }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.section) {
                header
                shortcuts
                VStack(spacing: Spacing.xs) {
                    monthHeader
                    weekdayRow
                    grid
                }
                .dynamicTypeSize(...Self.largestGridTextSize)
                Text(anchor == nil ? "Tap a start day, then an end day." : "Tap an end day, or the same day for one day.")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.lg)
            .padding(.bottom, Spacing.xl)
        }
        .background(Color.wbPaper)
    }

    // MARK: Header and shortcuts

    private var header: some View {
        HStack {
            Text("Dates")
                .wbType(.groupTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            Button("Done") { dismiss() }
                .wbType(.introBody)
                .foregroundStyle(Color.wbInk)
                .frame(minHeight: Spacing.touchTarget)
        }
    }

    private var shortcuts: some View {
        let options: [(title: String, range: ExploreDateRange?)] =
            [("Any date", nil), ("Today", viewModel.todayRange)] + (viewModel.weekendRange.map { [("This weekend", $0)] } ?? [])
        // One row when the pills fit whole; otherwise stacked, so nothing truncates at large text sizes.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xs) { shortcutButtons(options) }
            VStack(alignment: .leading, spacing: Spacing.xs) { shortcutButtons(options) }
        }
    }

    private func shortcutButtons(_ options: [(title: String, range: ExploreDateRange?)]) -> some View {
        ForEach(options, id: \.title) { option in
            Button {
                anchor = nil
                viewModel.setDates(option.range)
                dismiss()
            } label: {
                ExploreChipLabel(
                    title: option.title, systemImage: nil, showsChevron: false, isSelected: selection == option.range
                )
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selection == option.range ? .isSelected : [])
        }
    }

    // MARK: Month

    private var monthTitle: String {
        month.start(in: calendar)?
            .formatted(Date.FormatStyle(locale: .current, calendar: calendar, timeZone: calendar.timeZone).month(.wide).year())
            ?? ""
    }

    private func canPage(_ offset: Int) -> Bool { ExploreMonthGrid.canPage(from: month, offset: offset, today: viewModel.today) }

    private var monthHeader: some View {
        HStack {
            monthButton(systemImage: "chevron.left", label: "Previous month", enabled: canPage(-1), offset: -1)
            Spacer(minLength: Spacing.xs)
            monthMenu
            Spacer(minLength: Spacing.xs)
            monthButton(systemImage: "chevron.right", label: "Next month", enabled: canPage(1), offset: 1)
        }
    }

    private var monthMenu: some View {
        let today = viewModel.today
        let names = calendar.standaloneMonthSymbols
        return Menu {
            ForEach(ExploreMonthGrid.jumpYears(today: today), id: \.self) { year in
                Menu(String(year)) {
                    ForEach(ExploreMonthGrid.jumpMonths(in: year, today: today), id: \.self) { target in
                        let name = names[target.month - 1]
                        Button { month = target } label: {
                            if target == month {
                                Label(name, systemImage: "checkmark")
                            } else {
                                Text(name)
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Text(monthTitle)
                    .wbType(.groupTitle)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down").wbType(.metaStrong)
            }
            .foregroundStyle(Color.wbInk)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(monthTitle)
        .accessibilityHint("Choose a year, then a month")
    }

    private func monthButton(systemImage: String, label: String, enabled: Bool, offset: Int) -> some View {
        Button { month = ExploreMonthGrid.month(month, offset: offset) } label: {
            Image(systemName: systemImage)
                .foregroundStyle(enabled ? Color.wbInk : Color.wbSecondary)
                .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(ExploreMonthGrid.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let cells = ExploreMonthGrid.cells(for: month, calendar: calendar)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: Self.columnCount), spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day { dayCell(day) } else { Color.clear.frame(height: Spacing.touchTarget) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(monthTitle)
    }

    // MARK: Day cell

    private func dayCell(_ day: ExploreDay) -> some View {
        let isEnd = selection.map { $0.start == day || $0.end == day } ?? false
        let isInRange = selection?.contains(day) ?? false
        let isToday = day == viewModel.today
        return Button { tap(day) } label: {
            ZStack {
                if let selection, isInRange, !selection.isSingleDay { rangeBand(for: day, in: selection) }
                if isEnd {
                    Circle().fill(Color.wbInk)
                } else if isToday {
                    Circle().strokeBorder(Color.wbInk, lineWidth: Self.todayRingWidth)
                }
                Text("\(day.day)")
                    .wbType(.body)
                    .monospacedDigit()
                    .foregroundStyle(isEnd ? Color.wbPaper : Color.wbInk)
            }
            .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenDay(day, isToday: isToday))
        .accessibilityValue(spokenState(day))
        .accessibilityHint(anchor == nil ? "Starts a range here" : "Ends the range here")
        .accessibilityAddTraits(isInRange ? .isSelected : [])
    }

    /// A strip behind the day: the left half is filled unless this is the first day, the right half unless the last.
    private func rangeBand(for day: ExploreDay, in range: ExploreDateRange) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(day == range.start ? Color.clear : Color.wbFill)
            Rectangle().fill(day == range.end ? Color.clear : Color.wbFill)
        }
    }

    private func tap(_ day: ExploreDay) {
        let result = ExploreDateRange.tapping(day, anchor: anchor)
        anchor = result.anchor
        viewModel.setDates(result.range)
    }

    private func spokenDay(_ day: ExploreDay, isToday: Bool) -> String {
        let text = ExploreDateLabel.wideDay(day, calendar: calendar, locale: .current)
        return isToday ? "Today, \(text)" : text
    }

    private func spokenState(_ day: ExploreDay) -> String {
        guard let selection, selection.contains(day) else { return "" }
        if selection.isSingleDay { return "Selected" }
        if day == selection.start { return "Start" }
        if day == selection.end { return "End" }
        return "In range"
    }
}

// MARK: - Previews

#if DEBUG
private func sheetPreviewModel(daysFromToday: ClosedRange<Int>? = nil) -> ExploreViewModel {
    exploreFilterPreviewModel { model in
        guard let daysFromToday,
              let first = model.today.adding(days: daysFromToday.lowerBound, calendar: model.calendar),
              let last = model.today.adding(days: daysFromToday.upperBound, calendar: model.calendar)
        else { return }
        model.setDates(ExploreDateRange(first, last))
    }
}

#Preview("Date sheet · no selection") {
    ExploreDatePickerSheet(viewModel: sheetPreviewModel())
}

#Preview("Date sheet · range") {
    ExploreDatePickerSheet(viewModel: sheetPreviewModel(daysFromToday: 2...4))
}

#Preview("Date sheet · across months") {
    ExploreDatePickerSheet(viewModel: sheetPreviewModel(daysFromToday: 20...40))
}

#Preview("Date sheet · AX3") {
    ExploreDatePickerSheet(viewModel: sheetPreviewModel(daysFromToday: 2...4))
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
