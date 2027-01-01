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

    /// For someone who was there and isn't on Wristband.
    /// shortcut: no link, and joining doesn't confirm them; add both once there is an App Store page or a domain.
    static func invite(_ event: Event, locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        "You were there with me: \(Self.event(event, locale: locale, timeZone: timeZone)) Get the app and collect your wristband too."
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
