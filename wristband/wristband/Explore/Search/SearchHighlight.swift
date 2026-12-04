//
//  SearchHighlight.swift
//  wristband
//
//  Splits a hit's title around the typed text so the view can set the match in ExtraBold. Pure, so it is
//  tested without a view.
//

import Foundation

enum SearchHighlight {

    struct Segment: Equatable, Sendable {
        let text: String
        let isMatch: Bool
    }

    /// Splits `title` around every non-overlapping occurrence of the trimmed `query`, ignoring case and
    /// diacritics. The ranges come from the original string, so the segments always join back to `title`.
    /// An empty query or no match gives one unmarked segment.
    static func segments(of title: String, matching query: String, locale: Locale = .current) -> [Segment] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var segments: [Segment] = []
        var cursor = title.startIndex
        while !needle.isEmpty, cursor < title.endIndex,
              let range = title.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive], range: cursor..<title.endIndex, locale: locale) {
            if range.lowerBound > cursor { segments.append(Segment(text: String(title[cursor..<range.lowerBound]), isMatch: false)) }
            let match = String(title[range])
            if range.lowerBound == cursor, let last = segments.last, last.isMatch {
                segments[segments.count - 1] = Segment(text: last.text + match, isMatch: true)
            } else {
                segments.append(Segment(text: match, isMatch: true))
            }
            cursor = range.upperBound
        }
        if cursor < title.endIndex || segments.isEmpty { segments.append(Segment(text: String(title[cursor...]), isMatch: false)) }
        return segments
    }
}
