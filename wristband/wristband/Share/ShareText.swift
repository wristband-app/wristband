//
//  ShareText.swift
//  wristband
//
//  Plain-text share strings for a show and a person. No URL: the app has no universal-link domain.
//

import Foundation

nonisolated enum ShareText {
    /// "Night Fever at Rogers Place, Nov 7, 2026. On Wristband."
    static func event(_ event: Event, locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: timeZone)
        style = style.month(.abbreviated).day().year()
        return "\(event.name) at \(event.venueName), \(event.startsAt.formatted(style)). On Wristband."
    }

    /// "Maya Lee (@maya) on Wristband.", dropping whichever part is missing.
    static func person(_ header: FriendHeader) -> String {
        let displayName = header.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let shownName = (displayName?.isEmpty == false) ? displayName : nil
        switch (shownName, header.handle) {
        case let (name?, handle?): return "\(name) (\(handle)) on Wristband."
        case let (name?, nil): return "\(name) on Wristband."
        case let (nil, handle?): return "\(handle) on Wristband."
        case (nil, nil): return "Someone on Wristband."
        }
    }
}
