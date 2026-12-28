//
//  WristbandView.swift
//  wristband
//
//  The one flat wristband. Every wristband laid out in a list or header goes through here;
//  the looped kind is `WristbandRing`. Never hand-build either from raw shapes.
//
//  Display spec: design/v8/System.dc.html.
//

import SwiftUI

// MARK: - WristbandView

/// Usage:
/// ```swift
/// WristbandView(wristband: wristband, size: .row, variant: .yours)
/// WristbandView(wristband: wristband, size: .hero, variant: .friend(ownerFirstName: "Sam"))
/// ```
struct WristbandView: View {

    // MARK: - Nested types

    enum Size {
        case row
        case hero
    }

    /// Whose wristband it is. The colour comes from the show, not from this.
    enum Variant: Equatable, Hashable, Sendable {
        /// A show the current user collected.
        case yours
        /// A show a friend collected. The name feeds VoiceOver only; it is never shown visually.
        case friend(ownerFirstName: String)
        /// Not collected yet: white with a dashed outline.
        case notLogged
    }

    // MARK: - Inputs

    let wristband: Wristband
    let size: Size
    let variant: Variant
    /// Optional trailing text on the venue line (e.g. "+6 more" on a collapsed stack).
    /// Visual only; the VoiceOver label is unchanged.
    var subtitleSuffix: String? = nil
    /// Replaces the score, e.g. "9.3" for the average of a few friends. Visual only.
    var scoreText: String? = nil
    /// Replaces the venue where it's already written nearby, e.g. the city in the feed. Visual only.
    var place: String? = nil

    // MARK: - Environment

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    private var still: Bool { systemReduceMotion || reduceMotionOverride }

    // MARK: - Geometry (v8 System: 64pt band, scaled 1.25x for the hero)

    private var scale: CGFloat { size == .row ? 1 : 1.25 }
    private var isUncollected: Bool { variant == .notLogged }
    private var isStacked: Bool { dynamicTypeSize.isAccessibilitySize }
    private var outline: AnyShape {
        isStacked ? AnyShape(.rect(cornerRadius: Radius.sheet, style: .continuous)) : AnyShape(.capsule)
    }

    // MARK: - Body

    var body: some View {
        content
            .foregroundStyle(Color.wbInk)
            .frame(minHeight: 64 * scale)
            .background {
                ZStack {
                    Color.wbPaper
                    // Collecting a show runs its colour along the band from the clasp end.
                    wristband.style.color
                        .scaleEffect(x: isUncollected && !still ? 0 : 1, anchor: .leading)
                        .opacity(isUncollected && still ? 0 : 1)
                }
            }
            .clipShape(outline)
            .overlay {
                if isUncollected {
                    outline
                        .stroke(Color.wbInk, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        .padding(1)
                }
            }
            .wbAnimation(Motion.standard, value: isUncollected)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                WristbandAccessibilityLabel.label(for: wristband, variant: variant)
            )
    }

    @ViewBuilder
    private var content: some View {
        if isStacked {
            // Accessibility sizes: everything stacks so the name keeps the full width.
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) { dateLabels }
                    textColumn
                }
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                patternEnd.frame(minHeight: 28)
            }
        } else {
            HStack(spacing: 0) {
                VStack(spacing: 0) { dateLabels }
                    .frame(minWidth: 48 * scale, minHeight: 48 * scale)
                    .background(isUncollected ? Color.wbFill : Color.white, in: .capsule)
                    .padding(8 * scale)
                textColumn
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Spacing.xs)
                patternEnd
                    .frame(width: 84 * scale)
                    .frame(maxHeight: .infinity)
                    .padding(.leading, Spacing.xs)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var dateLabels: some View {
        Text(WristbandView.stubMonth(from: wristband.date))
            .wbType(size == .row ? .stubMonth : .overline)
        Text(WristbandView.stubDay(from: wristband.date))
            .wbType(size == .row ? .stubDay : .title)
    }

    @ViewBuilder
    private var textColumn: some View {
        let lines = isStacked ? nil : 1
        VStack(alignment: .leading, spacing: 1) {
            Text(wristband.eventName)
                .wbType(size == .hero ? .heroName : .rowTitle)
                .textCase(.uppercase)
                .lineLimit(lines)
            Text(WristbandView.subtitle(
                venue: place ?? wristband.venueName, date: wristband.date, suffix: subtitleSuffix
            ))
            .wbType(.heroVenue)
            .lineLimit(lines)
        }
    }

    private var patternEnd: some View {
        Group {
            if let score = wristband.score, Self.showsScoreRing(variant: variant, score: score) {
                Text(scoreText ?? "\(score)")
                    .wbType(size == .hero ? .heroScore : .rowScore)
                    .contentTransition(.numericText(value: Double(score)))
                    .padding(.horizontal, Spacing.xs)
                    .frame(minWidth: 44 * scale, minHeight: 40 * scale)
                    .background(Color.white, in: .capsule)
                    .padding(.vertical, isStacked ? Spacing.xs : 0)
                    .fixedSize()
                    .wbAnimation(Motion.flick, value: score)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isStacked ? nil : .infinity)
        .background {
            (isUncollected ? wristband.style.color : Color.wbInk)
                .mask { BandPattern(pattern: wristband.style.pattern) }
        }
    }

    // MARK: - Score helper

    /// Returns `true` when the score pill should be rendered.
    ///
    /// The pill is hidden when `score` is `nil` (no score yet) or the variant is
    /// `.notLogged` (shows no personal data). 
    /// Source: F1-02 spec AC-4 — "Score is suppressed when `wristband.score == nil`
    /// for all variants."
    static func showsScoreRing(variant: Variant, score: Int?) -> Bool {
        variant != .notLogged && score != nil
    }

    // MARK: - Date formatting helpers

    /// The venue line: "Venue · Year", plus "  ·  suffix" (two spaces each side) when a suffix is set.
    static func subtitle(
        venue: String,
        date: Date,
        suffix: String?,
        calendar: Calendar = .current
    ) -> String {
        let year = calendar.component(.year, from: date)
        let base = "\(venue) · \(year)"
        guard let suffix else { return base }
        return "\(base)  ·  \(suffix)"
    }

    /// Returns the 3-letter uppercase month abbreviation for the stub (e.g. "NOV").
    ///
    /// Locale defaults to `en_US_POSIX` so the stub reads identically worldwide,
    /// matching the HTML spec aesthetic. The calendar's timezone governs which
    /// calendar-day the date falls on; pass a UTC calendar in tests for determinism.
    static func stubMonth(
        from date: Date,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone // pin timezone so tests are deterministic
        formatter.dateFormat = "MMM"
        return formatter.string(from: date).uppercased()
    }

    /// Returns the zero-padded two-digit day for the stub (e.g. "07").
    static func stubDay(
        from date: Date,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        let day = calendar.component(.day, from: date)
        return String(format: "%02d", day)
    }
}

// MARK: - WristbandAccessibilityLabel

/// Builds the combined VoiceOver sentence for a wristband.
/// Pure function; no SwiftUI import; fully unit-testable without a view host.
enum WristbandAccessibilityLabel {

    /// Builds the accessibility label string for the given wristband and variant.
    ///
    /// Templates (from components.md):
    /// - `.yours`        → "Your wristband. <EventName>, <VenueName>, <Month D YYYY>. Rated <N> out of 10."
    /// - `.friend(name)` → "<name>'s wristband. <EventName>, <VenueName>, <Month D YYYY>. Rated <N> out of 10."
    /// - `.notLogged`    → "Not logged yet. <EventName>, <VenueName>, <Month D YYYY>."
    ///
    /// - Parameters:
    ///   - locale: Defaults to `en_US_POSIX` for deterministic dates in tests. Override for localisation.
    ///   - calendar: Defaults to Gregorian.
    static func label(
        for wristband: Wristband,
        variant: WristbandView.Variant,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> String {
        let dateString = formattedDate(wristband.date, locale: locale, calendar: calendar)
        let details = "\(wristband.eventName), \(wristband.venueName), \(dateString)."

        switch variant {
        case .yours:
            let rated = ratedClause(score: wristband.score)
            return "Your wristband. \(details)\(rated)"
        case .friend(let name):
            let rated = ratedClause(score: wristband.score)
            return "\(name)'s wristband. \(details)\(rated)"
        case .notLogged:
            return "Not logged yet. \(details)"
        }
    }

    // MARK: - Helpers

    private static func formattedDate(
        _ date: Date,
        locale: Locale,
        calendar: Calendar
    ) -> String {
        // Format: "November 7 2026" (wide month, day without zero-padding, full year)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone // pin timezone so tests are deterministic
        formatter.dateFormat = "MMMM d yyyy"
        return formatter.string(from: date)
    }

    /// Returns " Rated N out of 10." when score is non-nil, else empty string.
    private static func ratedClause(score: Int?) -> String {
        guard let score else { return "" }
        return " Rated \(score) out of 10."
    }
}

// MARK: - Previews

#Preview("WristbandView · default type") {
    let nov7 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 7))!
    let aug8 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 8, day: 8))!
    let oct31 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 10, day: 31))!
    let nov13 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 13))!

    let nightFever = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: nov7, score: 9, serial: 24)
    let folkFest   = Wristband(eventName: "Folk Fest · Day 2", venueName: "Gallagher Park", date: aug8, score: 9, serial: nil)
    let lowSat     = Wristband(eventName: "Low Satellites", venueName: "The Starlite Room", date: oct31, score: 7, serial: nil)
    let paperLanterns = Wristband(eventName: "Paper Lanterns", venueName: "Midway", date: nov13, score: nil, serial: nil)

    return ScrollView {
        VStack(spacing: Spacing.sm) {
            // Hero variants
            WristbandView(wristband: nightFever, size: .hero, variant: .yours)
            WristbandView(wristband: nightFever, size: .hero, variant: .friend(ownerFirstName: "Sam"))
            WristbandView(wristband: paperLanterns, size: .hero, variant: .notLogged)
            WristbandView(wristband: paperLanterns, size: .hero, variant: .yours)
            // Row variants
            WristbandView(wristband: folkFest, size: .row, variant: .yours)
            WristbandView(wristband: folkFest, size: .row, variant: .yours, subtitleSuffix: "+6 more")
            WristbandView(wristband: lowSat, size: .row, variant: .friend(ownerFirstName: "Sam"))
            WristbandView(wristband: paperLanterns, size: .row, variant: .notLogged)
        }
        .padding(Spacing.lg)
    }
    .background(Color.wbPaper)
}

#Preview("WristbandView · AX5") {
    let nov7 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 7))!
    let aug8 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 8, day: 8))!
    let oct31 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 10, day: 31))!
    let nov13 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 13))!

    let nightFever = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: nov7, score: 9, serial: 24)
    let folkFest   = Wristband(eventName: "Folk Fest · Day 2", venueName: "Gallagher Park", date: aug8, score: 9, serial: nil)
    let lowSat     = Wristband(eventName: "Low Satellites", venueName: "The Starlite Room", date: oct31, score: 7, serial: nil)
    let paperLanterns = Wristband(eventName: "Paper Lanterns", venueName: "Midway", date: nov13, score: nil, serial: nil)
    let commonwealth = Wristband(eventName: "Night Fever", venueName: "Commonwealth Stadium", date: nov7, score: 9, serial: 24)

    return ScrollView {
        VStack(spacing: Spacing.sm) {
            WristbandView(wristband: nightFever, size: .hero, variant: .yours)
            WristbandView(wristband: commonwealth, size: .hero, variant: .yours)
            WristbandView(wristband: nightFever, size: .hero, variant: .friend(ownerFirstName: "Sam"))
            WristbandView(wristband: paperLanterns, size: .hero, variant: .notLogged)
            WristbandView(wristband: folkFest, size: .row, variant: .yours)
            WristbandView(wristband: lowSat, size: .row, variant: .friend(ownerFirstName: "Sam"))
            WristbandView(wristband: paperLanterns, size: .row, variant: .notLogged)
        }
        .padding(Spacing.lg)
    }
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}
