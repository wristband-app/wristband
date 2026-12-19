//
//  ExploreDates.swift
//  wristband
//
//  The day range behind the Explore date filter (issue #170). Pure: no SwiftUI. Days are local
//  calendar days with an inclusive end; `window` turns them into the `from_ts` / `to_ts` bounds.
//

import Foundation

// MARK: - ExploreDay

/// A local calendar day. Ints, so hashing and the cache key are exact and don't drift with `now`.
struct ExploreDay: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Local midnight. `startOfDay` keeps it right across a DST change.
    func start(in calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
            .map { calendar.startOfDay(for: $0) }
    }

    func adding(days: Int, calendar: Calendar) -> ExploreDay? {
        start(in: calendar)
            .flatMap { calendar.date(byAdding: .day, value: days, to: $0) }
            .map { ExploreDay($0, calendar: calendar) }
    }

    static func < (lhs: ExploreDay, rhs: ExploreDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

// MARK: - ExploreDateRange

/// An inclusive range of local days. `init` orders the ends, so `start <= end` always.
struct ExploreDateRange: Hashable, Sendable {
    let start: ExploreDay
    let end: ExploreDay

    init(_ first: ExploreDay, _ second: ExploreDay) {
        start = min(first, second)
        end = max(first, second)
    }

    init(day: ExploreDay) { self.init(day, day) }

    var isSingleDay: Bool { start == end }

    func contains(_ day: ExploreDay) -> Bool { start <= day && day <= end }

    /// `from` is the start day's local midnight; `to` is the midnight after the end day (exclusive).
    func window(calendar: Calendar) -> (from: Date, to: Date)? {
        guard let from = start.start(in: calendar), let to = end.adding(days: 1, calendar: calendar)?.start(in: calendar)
        else { return nil }
        return (from, to)
    }

    static func today(now: Date, calendar: Calendar) -> ExploreDateRange {
        ExploreDateRange(day: ExploreDay(now, calendar: calendar))
    }

    /// The weekend containing `now` if it is one, else the next. Follows the calendar's locale.
    static func thisWeekend(now: Date, calendar: Calendar) -> ExploreDateRange? {
        guard let interval = calendar.dateIntervalOfWeekend(containing: now) ?? calendar.nextWeekend(startingAfter: now),
              let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end)
        else { return nil }
        return ExploreDateRange(ExploreDay(interval.start, calendar: calendar), ExploreDay(lastDay, calendar: calendar))
    }

    /// The calendar tap rule. No anchor: the day is a single-day range and the new anchor. With an anchor: the
    /// ordered range from the anchor to the day (the same day is one day), and the anchor is cleared.
    static func tapping(_ day: ExploreDay, anchor: ExploreDay?) -> (range: ExploreDateRange, anchor: ExploreDay?) {
        guard let anchor else { return (ExploreDateRange(day: day), day) }
        return (ExploreDateRange(anchor, day), nil)
    }
}

// MARK: - ExploreDateLabel

enum ExploreDateLabel {

    /// "Any date" (nil), "This weekend", "Today", "Sat 5 Dec", "Sat 5 – Sun 6 Dec".
    static func text(_ range: ExploreDateRange?, now: Date, calendar: Calendar, locale: Locale) -> String {
        if let named = namedLabel(range, now: now, calendar: calendar) { return named }
        guard let range, let first = range.start.start(in: calendar) else { return "Any date" }
        let includesYear = needsYear(range, now: now, calendar: calendar)
        if range.isSingleDay {
            let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.abbreviated).day().month(.abbreviated)
            return normalised(first.formatted(includesYear ? style.year() : style))
        }
        guard let last = range.end.start(in: calendar) else { return "Any date" }
        let style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        return normalised((first..<last).formatted(includesYear ? style.year() : style))
    }

    /// VoiceOver: "Any date", "This weekend", "Today", "Saturday, December 5",
    /// "Saturday, December 5 to Sunday, December 6".
    static func spoken(_ range: ExploreDateRange?, now: Date, calendar: Calendar, locale: Locale) -> String {
        if let named = namedLabel(range, now: now, calendar: calendar) { return named }
        guard let range else { return "Any date" }
        let includesYear = needsYear(range, now: now, calendar: calendar)
        let days = [range.start, range.end].map { wideDay($0, includesYear: includesYear, calendar: calendar, locale: locale) }
        return range.isSingleDay ? days.first ?? "Any date" : days.joined(separator: " to ")
    }

    /// "Saturday, December 5": the spoken form of one day, shared with the calendar's day cells.
    static func wideDay(_ day: ExploreDay, includesYear: Bool = false, calendar: Calendar, locale: Locale) -> String {
        guard let date = day.start(in: calendar) else { return "" }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.wide).month(.wide).day()
        return normalised(date.formatted(includesYear ? style.year() : style))
    }

    /// Weekend is checked before Today, so on a Sunday "This weekend" (Sat to Sun) stays distinct from Sun to Sun.
    private static func namedLabel(_ range: ExploreDateRange?, now: Date, calendar: Calendar) -> String? {
        guard let range else { return "Any date" }
        if range == ExploreDateRange.thisWeekend(now: now, calendar: calendar) { return "This weekend" }
        if range == ExploreDateRange.today(now: now, calendar: calendar) { return "Today" }
        return nil
    }

    private static func needsYear(_ range: ExploreDateRange, now: Date, calendar: Calendar) -> Bool {
        let thisYear = calendar.component(.year, from: now)
        return range.start.year != thisYear || range.end.year != thisYear
    }

    /// Newer ICU puts thin and narrow no-break spaces in dates; a plain space reads the same.
    private static func normalised(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{2009}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
    }
}

// MARK: - ExploreMonthGrid

enum ExploreMonthGrid {

    private static let daysPerWeek = 7

    /// The days of the month containing `month`, with leading nils so column 0 is `calendar.firstWeekday` and
    /// trailing nils so the last week is full.
    static func cells(for month: ExploreDay, calendar: Calendar) -> [ExploreDay?] {
        guard let first = ExploreDay(year: month.year, month: month.month, day: 1).start(in: calendar),
              let days = calendar.range(of: .day, in: .month, for: first)
        else { return [] }
        let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + daysPerWeek) % daysPerWeek
        var cells: [ExploreDay?] = Array(repeating: nil, count: leading)
        cells += days.map { ExploreDay(year: month.year, month: month.month, day: $0) }
        let trailing = (daysPerWeek - cells.count % daysPerWeek) % daysPerWeek
        return cells + Array(repeating: nil, count: trailing)
    }

    /// How far ahead the calendar can page.
    static let monthsAhead = 12

    /// The first day of the month `offset` months from the one containing `day`.
    static func month(_ day: ExploreDay, offset: Int) -> ExploreDay {
        let total = day.year * 12 + (day.month - 1) + offset
        return ExploreDay(year: total / 12, month: total % 12 + 1, day: 1)
    }

    /// The earliest month the calendar shows (past events, #173). setlist.fm history reaches back decades,
    /// but 2000 covers the shows people look for.
    static let earliestMonth = ExploreDay(year: 2000, month: 1, day: 1)

    static func jumpYears(today: ExploreDay) -> [Int] {
        Array(stride(from: month(today, offset: monthsAhead).year, through: earliestMonth.year, by: -1))
    }

    static func jumpMonths(in year: Int, today: ExploreDay) -> [ExploreDay] {
        (1...12).map { ExploreDay(year: year, month: $0, day: 1) }
            .filter { isAvailable($0, today: today) }
    }

    /// Paging back stops at `earliestMonth`, forward at `monthsAhead` months after today's.
    static func canPage(from shown: ExploreDay, offset: Int, today: ExploreDay) -> Bool {
        isAvailable(month(shown, offset: offset), today: today)
    }

    private static func isAvailable(_ target: ExploreDay, today: ExploreDay) -> Bool {
        return target >= earliestMonth && target <= month(today, offset: monthsAhead)
    }

    /// Very short weekday symbols, rotated to start at `calendar.firstWeekday`.
    static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }
}
