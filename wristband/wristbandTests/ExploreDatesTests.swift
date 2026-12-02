//
//  ExploreDatesTests.swift
//  wristbandTests
//
//  The Explore date range maths, labels and month grid (issue #170), plus the invariant that the filter
//  row's height never depends on its labels.
//

import Foundation
import SwiftUI
import Testing
import UIKit
@testable import wristband

@MainActor
@Suite("ExploreDates")
struct ExploreDatesTests {

    private func calendar(_ zone: String = "America/Edmonton", firstWeekday: Int = 1, locale: String = "en_CA") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        calendar.locale = Locale(identifier: locale)
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func day(_ month: Int, _ day: Int, year: Int = 2026) -> ExploreDay {
        ExploreDay(year: year, month: month, day: day)
    }

    /// Wed 2 Dec 2026 20:00 in Edmonton.
    private func wednesday(_ calendar: Calendar) -> Date {
        day(12, 2).start(in: calendar)!.addingTimeInterval(20 * 3600)
    }

    private func at(_ date: ExploreDay, _ calendar: Calendar) -> Date { date.start(in: calendar)!.addingTimeInterval(20 * 3600) }

    // MARK: window

    @Test func aSingleDayWindowIsMidnightToMidnight() throws {
        let calendar = calendar()
        let window = try #require(ExploreDateRange(day: day(12, 10)).window(calendar: calendar))
        #expect(window.from == day(12, 10).start(in: calendar))
        #expect(window.to == day(12, 11).start(in: calendar))
    }

    @Test func aRangeEndsAtTheMidnightAfterItsLastDay() throws {
        let calendar = calendar()
        let window = try #require(ExploreDateRange(day(12, 10), day(12, 12)).window(calendar: calendar))
        #expect(window.to == day(12, 13).start(in: calendar))
    }

    @Test func theDaylightSavingDayIsTwentyThreeHours() throws {
        let calendar = calendar()
        let window = try #require(ExploreDateRange(day: day(3, 8)).window(calendar: calendar))
        #expect(window.to.timeIntervalSince(window.from) == 23 * 3600)
    }

    @Test func reversedEndsAreOrdered() {
        let range = ExploreDateRange(day(12, 12), day(12, 10))
        #expect(range.start == day(12, 10))
        #expect(range.end == day(12, 12))
    }

    // MARK: today and weekend

    @Test func todayIsTheLocalDay() {
        let calendar = calendar()
        #expect(ExploreDateRange.today(now: wednesday(calendar), calendar: calendar) == ExploreDateRange(day: day(12, 2)))
    }

    @Test func theWeekendIsSaturdayToSundayFromAnyDayOfTheWeek() {
        let calendar = calendar()
        let weekend = ExploreDateRange(day(12, 5), day(12, 6))
        for date in [day(12, 2), day(12, 5), day(12, 6)] {
            #expect(ExploreDateRange.thisWeekend(now: at(date, calendar), calendar: calendar) == weekend)
        }
    }

    // MARK: tap reducer

    @Test func tappingWithoutAnAnchorStartsASingleDayRange() {
        let result = ExploreDateRange.tapping(day(12, 10), anchor: nil)
        #expect(result.range == ExploreDateRange(day: day(12, 10)))
        #expect(result.anchor == day(12, 10))
    }

    @Test func tappingLaterOrEarlierCompletesTheRangeInOrder() {
        let later = ExploreDateRange.tapping(day(12, 12), anchor: day(12, 10))
        let earlier = ExploreDateRange.tapping(day(12, 10), anchor: day(12, 12))
        #expect(later.range == ExploreDateRange(day(12, 10), day(12, 12)))
        #expect(earlier.range == later.range)
        #expect(later.anchor == nil && earlier.anchor == nil)
    }

    @Test func tappingTheSameDayTwiceIsOneDay() {
        let result = ExploreDateRange.tapping(day(12, 10), anchor: day(12, 10))
        #expect(result.range == ExploreDateRange(day: day(12, 10)))
        #expect(result.anchor == nil)
    }

    // MARK: labels

    private func label(_ range: ExploreDateRange?, now: Date, _ calendar: Calendar, _ locale: String = "en_GB") -> String {
        ExploreDateLabel.text(range, now: now, calendar: calendar, locale: Locale(identifier: locale))
    }

    @Test func namedLabelsWinHoweverTheRangeWasChosen() {
        let calendar = calendar()
        let now = wednesday(calendar)
        #expect(label(nil, now: now, calendar) == "Any date")
        #expect(label(ExploreDateRange(day: day(12, 2)), now: now, calendar) == "Today")
        #expect(label(ExploreDateRange(day(12, 6), day(12, 5)), now: now, calendar) == "This weekend")
    }

    @Test func onSundaySundayAloneIsTodayNotTheWeekend() {
        let calendar = calendar()
        #expect(label(ExploreDateRange(day: day(12, 6)), now: at(day(12, 6), calendar), calendar) == "Today")
    }

    @Test func formattedLabelsMatchTheLocale() {
        let calendar = calendar()
        let now = wednesday(calendar)
        #expect(label(ExploreDateRange(day: day(12, 9)), now: now, calendar) == "Wed 9 Dec")
        #expect(label(ExploreDateRange(day(12, 10), day(12, 12)), now: now, calendar) == "Thu 10 Dec – Sat 12 Dec")  // ICU keeps the month on both ends when weekdays are shown
        #expect(label(ExploreDateRange(day: day(12, 9)), now: now, calendar, "en_US") == "Wed, Dec 9")
    }

    @Test func aRangeInAnotherYearShowsTheYear() {
        let calendar = calendar()
        let text = label(ExploreDateRange(day(12, 30), day(1, 2, year: 2027)), now: wednesday(calendar), calendar)
        #expect(text.contains("2027"))
    }

    @Test func spokenLabelsUseWideNames() {
        let calendar = calendar()
        let now = wednesday(calendar)
        let spoken = ExploreDateLabel.spoken(
            ExploreDateRange(day(12, 10), day(12, 12)), now: now, calendar: calendar, locale: Locale(identifier: "en_US")
        )
        #expect(spoken == "Thursday, December 10 to Saturday, December 12")
    }

    // MARK: month grid

    @Test func decemberPadsToTheFirstWeekday() {
        let sundayFirst = ExploreMonthGrid.cells(for: day(12, 1), calendar: calendar(firstWeekday: 1))
        let mondayFirst = ExploreMonthGrid.cells(for: day(12, 1), calendar: calendar(firstWeekday: 2))
        #expect(sundayFirst.prefix(while: { $0 == nil }).count == 2)
        #expect(mondayFirst.prefix(while: { $0 == nil }).count == 1)
        for cells in [sundayFirst, mondayFirst] {
            #expect(cells.count % 7 == 0)
            #expect(cells.compactMap { $0 }.count == 31)
        }
    }

    @Test func weekdaySymbolsRotateToTheFirstWeekday() {
        let sunday = ExploreMonthGrid.weekdaySymbols(calendar: calendar(firstWeekday: 1))
        let monday = ExploreMonthGrid.weekdaySymbols(calendar: calendar(firstWeekday: 2))
        #expect(monday == Array(sunday[1...] + sunday[..<1]))
    }

    // MARK: band height

    /// The filter row sits in the map's top safe-area inset, so its height may depend only on the text size.
    private func rowHeight(_ configure: (ExploreViewModel) -> Void, size: DynamicTypeSize) -> CGFloat {
        let model = exploreFilterPreviewModel(configure)
        let row = ExploreFilterRow(viewModel: model, onOpenDates: {}).environment(\.dynamicTypeSize, size)
        let host = UIHostingController(rootView: row)
        return host.sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude)).height
    }

    @Test(arguments: [DynamicTypeSize.large, .accessibility3])
    func theFilterRowHeightIgnoresTheLabels(size: DynamicTypeSize) {
        let heights = [
            rowHeight({ _ in }, size: size),
            rowHeight({ $0.setDates($0.weekendRange) }, size: size),
            rowHeight({
                $0.setDates(ExploreDateRange($0.today, $0.today.adding(days: 40, calendar: $0.calendar) ?? $0.today))
                $0.toggleCategory(.concert)
                $0.toggleCategory(.festival)
                $0.toggleCategory(.club)
            }, size: size),
        ]
        #expect(heights[0] > 0)
        #expect(Set(heights).count == 1)
    }
}
