//
//  DateTile.swift
//  wristband
//
//  The 44pt date stub on its own, for dense lists: Lineup, Search, Tour.
//  Component reference: .claude/skills/wristband-ui/components.md "DateTile" row.
//  Display spec: design/v4/screens/V4System.dc.html line 98.
//
//  Accessibility: fully hidden from VoiceOver. The surrounding row owns the
//  combined label that describes this tile's content.
//
//  Callers pre-format the month abbreviation (e.g. "JUL") and zero-padded day
//  (e.g. "22") at the call site. Use `WristbandView.stubMonth(from:)` and
//  `WristbandView.stubDay(from:)` to format from a Date so the formatting lives
//  in one place.
//

import SwiftUI

/// A 44 × 44pt date stub showing month over day.
///
/// Usage:
/// ```swift
/// DateTile(month: "JUL", day: "22", filled: true)   // orange background
/// DateTile(month: "NOV", day: "14", filled: false)  // fill background
/// ```
struct DateTile: View {

    /// Pre-formatted 3-letter uppercase month abbreviation, e.g. "JUL".
    let month: String
    /// Zero-padded two-digit day, e.g. "22".
    let day: String
    /// `true` → orange (collected indicator); `false` → fill (upcoming / not collected).
    let filled: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(month)
                .wbType(.tileMonth) // V4System line 98: letter-spacing: 1px (differs from row stubMonth 1.2px)
                .textCase(.uppercase)
            Text(day)
                .wbType(.tileDay)
        }
        .foregroundStyle(Color.wbInk)
        // V4System line 98: 44 × 44pt. A minimum, not a fixed frame, so AX sizes grow the
        // tile instead of truncating (accessibility.md "never truncate").
        .padding(Spacing.xxs)
        .frame(minWidth: 44, minHeight: 44)
        .fixedSize()
        .background(
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .fill(filled ? Color.wbOrange : Color.wbFill)
                // V4System line 98: `background: #E4410A` (wbOrange) or `#F4F4F7` (wbFill)
        )
        .accessibilityHidden(true) // The surrounding row owns the combined label
    }
}

// MARK: - Preview

#Preview("DateTile") {
    HStack(spacing: Spacing.xs) {
        DateTile(month: "JUL", day: "22", filled: true)
        DateTile(month: "NOV", day: "14", filled: false)
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}
