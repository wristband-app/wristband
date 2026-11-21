//
//  ReadyModel.swift
//  wristband
//
//  F9-07: pure rules for the "You're in" step: which shows to offer, the greeting name and the
//  date wording. Copy is verbatim from design/v4/screens/V4Ready.dc.html.
//

import Foundation

/// The fields of `profiles` the Ready step reads. All optional: a missing value is just "not set".
struct ReadyProfile: Equatable, Sendable {
    var displayName: String?
    var username: String?
    var city: String?
}

enum ReadyModel {

    static let lookbackDays = 90
    static let queryLimit = 20
    static let rowCount = 3

    /// Local shows first, then the rest, without duplicates or shows already logged.
    static func pick(local: [Event], anywhere: [Event], logged: Set<UUID>, count: Int = rowCount) -> [Event] {
        var seen = logged
        return (local + anywhere).filter { seen.insert($0.id).inserted }.prefix(count).map { $0 }
    }

    /// First word of the display name, else the username, else nil.
    static func greetingName(displayName: String?, username: String?) -> String? {
        let first = displayName?.split(whereSeparator: \.isWhitespace).first.map(String.init)
        if let first { return first }
        let handle = username?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return handle.isEmpty ? nil : handle
    }

    /// "Last night", "Tonight", or "Oct 31" (with the year when it is not this year).
    static func whenLabel(for date: Date, now: Date, calendar: Calendar = .current) -> String {
        if let phrase = relativePhrase(for: date, now: now, calendar: calendar) { return phrase.capitalizedFirst }
        return dateText(date, now: now, calendar: calendar, month: "MMM")
    }

    /// Spoken form: "last night", "tonight", "October 31".
    static func spokenWhen(for date: Date, now: Date, calendar: Calendar = .current) -> String {
        relativePhrase(for: date, now: now, calendar: calendar) ?? dateText(date, now: now, calendar: calendar, month: "MMMM")
    }

    private static func relativePhrase(for date: Date, now: Date, calendar: Calendar) -> String? {
        if calendar.isDate(date, inSameDayAs: now) { return "tonight" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) { return "last night" }
        return nil
    }

    private static var formatterCache: [String: DateFormatter] = [:]

    private static func dateText(_ date: Date, now: Date, calendar: Calendar, month: String) -> String {
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let format = sameYear ? "\(month) d" : "\(month) d, yyyy"
        let formatter: DateFormatter
        if let cached = formatterCache[format] { formatter = cached } else {
            formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            formatterCache[format] = formatter
        }
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        return formatter.string(from: date)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
