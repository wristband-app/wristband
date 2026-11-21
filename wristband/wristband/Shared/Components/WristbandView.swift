//
//  WristbandView.swift
//  wristband
//
//  The one wristband component. Every wristband in the app goes through here.
//  NEVER hand-build a wristband from raw shapes anywhere else.
//
//  Display spec: design/v4/screens/V4System.dc.html lines 52–99.
//  Component reference: .claude/skills/wristband-ui/components.md
//
//  Notches: the two circles that simulate cut-outs are painted in `pageColor`, so they
//  read as bites only when the band sits on that colour (paper by default; pass
//  `.wbNight` on Reveal F4-03). Pass `pageColor: .clear` (Share export F8-01) and the
//  circles become real transparent cut-outs instead (destinationOut inside a
//  compositing group). An `@Environment(\.wbPageColor)` is deferred until a second
//  consumer appears.
//

import SwiftUI

// MARK: - WristbandView

/// Renders a wristband in the row or hero size across the three variants.
///
/// Usage:
/// ```swift
/// WristbandView(wristband: wristband, size: .row, variant: .yours)
/// WristbandView(wristband: wristband, size: .hero, variant: .friend("Sam"))
/// WristbandView(wristband: wristband, size: .row, variant: .notLogged, pageColor: .wbPaper)
/// ```
struct WristbandView: View {

    // MARK: - Nested types

    /// The two rendering sizes of a wristband.
    enum Size {
        case row
        case hero
    }

    /// The three ownership variants of a wristband.
    enum Variant: Equatable, Hashable, Sendable {
        /// A show the current user collected.
        case yours
        /// A show a friend collected. The name feeds VoiceOver only; it is never shown visually.
        case friend(ownerFirstName: String)
        /// An upcoming or unlogged show.
        case notLogged
    }

    // MARK: - Inputs

    let wristband: Wristband
    let size: Size
    let variant: Variant
    /// The colour of the page this band sits on. Used to paint the notch circles
    /// so they read as bites out of the band. Defaults to paper; pass `.wbNight`
    /// on Collected / Share screens.
    var pageColor: Color = .wbPaper
    /// Optional trailing text on the venue line (e.g. "+6 more" on a collapsed stack).
    /// Visual only; the VoiceOver label is unchanged.
    var subtitleSuffix: String? = nil

    // MARK: - Environment

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Score ring diameters scaled with their score type style (same bases as default: 34 / 44).
    @ScaledMetric(relativeTo: .body) private var scaledRowDiameter: CGFloat = 34
    @ScaledMetric(relativeTo: .title3) private var scaledHeroDiameter: CGFloat = 44

    // MARK: - Derived geometry constants

    /// Minimum height for the band's outer frame.
    private var minHeight: CGFloat {
        // V4System.dc.html: row 56px, hero 96px
        size == .row ? 56 : 96
    }

    /// Corner radius for the band's rounded rect.
    private var cornerRadius: CGFloat {
        size == .row ? Radius.row : Radius.hero
    }

    /// Width of the date stub section.
    private var stubWidth: CGFloat {
        // V4System.dc.html: row stub 52px, hero stub 68px
        size == .row ? 52 : 68
    }

    /// X position of the left edge of the perforation notch circles.
    private var notchX: CGFloat {
        // V4System.dc.html lines 68–69 (row): left: 46px; lines 55–56 (hero): left: 62px
        return size == .row ? 46 : 62
    }

    // MARK: - Colour helpers

    private var surfaceColor: Color {
        switch variant {
        case .yours:     return .wbBandOrange
        case .friend:    return .wbInk
        case .notLogged: return .wbPaper
        }
    }

    private var foregroundColor: Color {
        switch variant {
        case .yours:     return .wbInk
        case .friend:    return .white
        case .notLogged: return .wbInk
        }
    }

    // MARK: - Body

    var body: some View {
        bandWithNotches
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        // The hairline outline must be drawn after clip so it follows the rounded rect edge.
        .overlay {
            if variant == .notLogged {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.wbHairline, lineWidth: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            WristbandAccessibilityLabel.label(for: wristband, variant: variant)
        )
    }

    private var bandWithNotches: some View {
        let band = ZStack(alignment: .topLeading) {
            // Layer 1: surface fill
            surfaceLayer

            // Layer 2: content (stub | perf | body | score | barcode)
            contentLayer
        }
        .frame(minHeight: minHeight)
        // Layer 3: notch circles — GeometryReader sits inside an overlay so the
        // band's intrinsic content drives layout, not the GeometryReader.
        // At accessibility sizes the notches ride on the horizontal perforation instead.
        .overlay(alignment: .topLeading) {
            if !dynamicTypeSize.isAccessibilitySize {
                GeometryReader { proxy in
                    notchesLayer(height: proxy.size.height)
                }
            }
        }
        return Group {
            if pageColor == .clear {
                // destinationOut notches only erase within this group, so isolate it.
                band.compositingGroup()
            } else {
                band
            }
        }
    }

    // MARK: - Layer 1: Surface

    private var surfaceLayer: some View {
        surfaceColor
    }

    // MARK: - Layer 2: Content

    private var contentLayer: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Accessibility sizes: the stub stacks above the body as one "NOV 07" line
                // so the text column gets the band's full width.
                VStack(spacing: 0) {
                    axStubLine
                    axPerforation
                    bodyView
                }
            } else {
                HStack(spacing: 0) {
                    stubView
                    perforationView
                    bodyView
                }
            }
        }
        .foregroundStyle(foregroundColor)
    }

    // MARK: - Date stub

    private var stubView: some View {
        VStack(spacing: 0) {
            Text(WristbandView.stubMonth(from: wristband.date))
                .wbType(size == .row ? .stubMonth : .overline)
                .textCase(.uppercase)
                .accessibilityHidden(true)
            Text(WristbandView.stubDay(from: wristband.date))
                .wbType(size == .row ? .stubDay : .heroDay)
                .accessibilityHidden(true)
        }
        .frame(width: stubWidth)
        .frame(maxHeight: .infinity)
    }

    /// Accessibility sizes: month and day on one line, aligned with the body's leading edge.
    private var axStubLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
            Text(WristbandView.stubMonth(from: wristband.date))
                .wbType(size == .row ? .stubMonth : .overline)
                .textCase(.uppercase)
            Text(WristbandView.stubDay(from: wristband.date))
                .wbType(size == .row ? .stubDay : .heroDay)
        }
        .padding(.leading, size == .hero ? 18 : 15) // same as bodyView
        .padding(.trailing, size == .hero ? 14 : 11)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    // MARK: - Perforation

    private var perforationView: some View {
        // V4System.dc.html: `border-left: 1.5px dashed currentColor; opacity: 0.4; margin: 9px 0`
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0.75, y: 9))                   // V4System line 54: margin: 9px 0
            path.addLine(to: CGPoint(x: 0.75, y: size.height - 9))  // V4System line 54: margin: 9px 0
            context.stroke(
                path,
                with: .foreground,
                style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])    // V4System: 1.5px dashed
            )
        }
        .foregroundStyle(foregroundColor.opacity(0.4))
        .frame(width: 1.5)
        .frame(maxHeight: .infinity)
        .accessibilityHidden(true)
    }

    /// Accessibility sizes: the perforation turned horizontal. Its overlay draws the two side
    /// notches centred on the band's edges; the band's clip shape cuts them to half-bites.
    private var axPerforation: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 9, y: 0.75))
            path.addLine(to: CGPoint(x: size.width - 9, y: 0.75))
            context.stroke(
                path,
                with: .foreground,
                style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])
            )
        }
        .foregroundStyle(foregroundColor.opacity(0.4))
        .frame(height: 1.5)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            notchCircle.frame(width: 14, height: 14).offset(x: -7) // V4System: 14px notch
        }
        .overlay(alignment: .trailing) {
            notchCircle.frame(width: 14, height: 14).offset(x: 7)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Body

    // V4System line 57 (hero): `flex: 1; padding: 0 14px 0 18px; display: flex; align-items: center; gap: 12px`
    // V4System line 70 (row):  `flex: 1; padding: 0 11px 0 15px; display: flex; align-items: center; gap: 10px`
    // The padding and gap wrap the text column, score ring, and barcode together so the ring
    // has the same trailing clearance from the band's edge as the text has from the perforation.
    private var bodyView: some View {
        bodyContent
            .padding(.leading, size == .hero ? 18 : 15) // V4System lines 57, 70
            .padding(.trailing, size == .hero ? 14 : 11) // V4System lines 57, 70
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
    }

    @ViewBuilder
    private var bodyContent: some View {
        let showsScore = WristbandView.showsScoreRing(variant: variant, score: wristband.score)
        if dynamicTypeSize.isAccessibilitySize {
            // Accessibility sizes: the score ring drops under the text so the name column
            // keeps the full width; the decorative barcode is omitted.
            VStack(alignment: .leading, spacing: Spacing.xs) {
                textColumnView
                if showsScore { scoreView }
            }
            .padding(.vertical, Spacing.xs)
        } else {
            HStack(spacing: size == .hero ? 12 : 10) { // V4System lines 57 (gap: 12px), 70 (gap: 10px)
                textColumnView
                if showsScore {
                    scoreView
                }
                if size == .hero && variant != .notLogged {
                    barcodeView
                }
            }
        }
    }

    private var textColumnView: some View {
        VStack(alignment: .leading, spacing: 1) {
            if size == .hero {
                serialLabel
            }
            eventNameLabel
            venueSubtitle
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var serialLabel: some View {
        if let serial = wristband.serial {
            Text(String(format: "NO. %04d", serial))
                .wbType(.serial) // V4System line 58: 9px ExtraBold +1.4 (not .wbOverline 11px +1.2)
                .textCase(.uppercase)
                .opacity(0.7) // V4System line 58: opacity: 0.7
                .padding(.bottom, 3) // V4System line 58: margin-bottom: 3px
                .accessibilityHidden(true)
        }
    }

    private var eventNameLabel: some View {
        Text(wristband.eventName)
            .wbType(size == .hero ? .heroName : .rowTitle)
            .textCase(.uppercase)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
    }

    private var venueSubtitle: some View {
        let subtitle = WristbandView.subtitle(
            venue: wristband.venueName, date: wristband.date, suffix: subtitleSuffix
        )
        return Text(subtitle)
            .wbType(size == .hero ? .heroVenue : .rowVenue) // V4System line 58 (12px) / lines 71,82,93 (11px); .wbMeta is 13px
            .foregroundStyle(
                variant == .notLogged ? Color.wbSecondary : foregroundColor.opacity(0.8)
            )
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
    }

    // MARK: - Score ring

    private var scoreView: some View {
        let defaultDiameter: CGFloat = size == .hero ? 44 : 34 // V4System lines 59, 72
        let scaledDiameter = size == .hero ? scaledHeroDiameter : scaledRowDiameter
        let diameter = dynamicTypeSize.isAccessibilitySize ? scaledDiameter : defaultDiameter
        return ZStack {
            Circle()
                .strokeBorder(foregroundColor, lineWidth: 1.5) // V4System: 1.5px solid currentColor
            if let score = wristband.score {
                Text("\(score)")
                    .wbType(size == .hero ? .heroScore : .rowScore) // V4System lines 59 (20px 800), 72 (15px 800)
            }
        }
        .frame(minWidth: diameter, minHeight: diameter)
        .fixedSize()
    }

    // MARK: - Barcode (hero only, decorative)

    private var barcodeView: some View {
        // V4System line 60: repeating-linear-gradient(90deg,
        //   currentColor 0 2px, transparent 2px 4px,
        //   currentColor 4px 5px, transparent 5px 8px,
        //   currentColor 8px 11px, transparent 11px 13px)
        // Tiled twice across 22pt width.
        Canvas { context, size in
            let barPatterns: [(x: CGFloat, width: CGFloat)] = [
                (0, 2), (4, 1), (8, 3),   // first tile (0–13)
                (13, 2), (17, 1), (21, 1)  // second tile (13–26, clamped to 22)
            ]
            for bar in barPatterns {
                let rect = CGRect(x: bar.x, y: 0, width: bar.width, height: size.height)
                context.fill(Path(rect), with: .foreground)
            }
        }
        .frame(width: 22, height: 44) // V4System line 60: 22px × 44px
        .foregroundStyle(foregroundColor)
        .opacity(0.85) // V4System line 60: opacity: 0.85
        .fixedSize()
        .accessibilityHidden(true)
    }

    // MARK: - Layer 3: Notches

    private func notchesLayer(height: CGFloat) -> some View {
        // V4System lines 55–56 (hero) / 68–69 (row):
        //   position: absolute; width: 14px; height: 14px; border-radius: 7px
        //   top notch: top: -7px  →  centre at y = 0
        //   bottom notch: bottom: -7px → centre at y = bandHeight
        let diameter: CGFloat = 14 // V4System: 14px
        let halfDiameter: CGFloat = diameter / 2
        return ZStack(alignment: .topLeading) {
            // Top notch: circle centre sits on the top edge
            notchCircle
                .frame(width: diameter, height: diameter)
                .offset(x: notchX, y: -halfDiameter) // V4System: top: -7px
            // Bottom notch: circle centre sits on the bottom edge
            notchCircle
                .frame(width: diameter, height: diameter)
                .offset(x: notchX, y: height - halfDiameter) // V4System: bottom: -7px
        }
        .accessibilityHidden(true)
    }

    /// Paper/Night: a circle painted in the page colour. Clear: an erasing circle (real cut-out).
    @ViewBuilder
    private var notchCircle: some View {
        if pageColor == .clear {
            Circle().fill(Color.black).blendMode(.destinationOut)
        } else {
            Circle().fill(pageColor)
        }
    }

    // MARK: - Score ring helper

    /// Returns `true` when the score ring should be rendered.
    ///
    /// The ring is hidden when `score` is `nil` (no score yet) or the variant is
    /// `.notLogged` (shows no personal data). Used in `bodyView` and in unit tests.
    /// Source: F1-02 spec AC-4 — "Score ring is suppressed when `wristband.score == nil`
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
            // F1-02: .yours hero with score: nil — ring must be hidden (AC-4)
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
