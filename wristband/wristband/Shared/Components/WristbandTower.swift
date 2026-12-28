//
//  WristbandTower.swift
//  wristband
//
//  The looped wristband and the stack it lands on (design/v8/System.dc.html, "tower").
//

import SwiftUI

// MARK: - One looped band

struct WristbandRing: View {

    /// `nil` draws a plain grey ring: a show the viewer wasn't at.
    let style: BandStyle?
    var radiusX: CGFloat = 92
    var radiusY: CGFloat = 30
    var width: CGFloat = 20
    /// Fills the middle and the gap around the band so it covers the one beneath.
    var pageColor: Color = .wbPaper
    /// Overrides the show colour (the new band on a page already flooded with it).
    var bandColor: Color? = nil

    var body: some View {
        ZStack {
            Ellipse().fill(pageColor)
            Ellipse().stroke(pageColor, lineWidth: width + 5)
            Ellipse().stroke(bandColor ?? style?.color ?? .wbGhostBand, lineWidth: width)
            if let style {
                Ellipse().stroke(Color.wbInk, style: patternStroke(style.pattern))
            }
        }
        .frame(width: radiusX * 2, height: radiusY * 2)
        .accessibilityHidden(true)
    }

    private func patternStroke(_ pattern: BandStyle.Pattern) -> StrokeStyle {
        let k = width / 20
        return switch pattern {
        case .stripes: StrokeStyle(lineWidth: width, dash: [5 * k, 13 * k])
        case .dots:    StrokeStyle(lineWidth: width * 0.36, lineCap: .round, dash: [0.1, 13 * k])
        case .check:   StrokeStyle(lineWidth: width * 0.5, dash: [9 * k, 9 * k])
        case .bars:    StrokeStyle(lineWidth: width, dash: [3 * k, 7 * k])
        case .scales:  StrokeStyle(lineWidth: width * 0.3, lineCap: .round, dash: [8 * k, 9 * k])
        case .lines:   StrokeStyle(lineWidth: width * 0.2)
        }
    }
}

/// A single looped band used as a list thumbnail.
struct WristbandThumbnail: View {
    /// `nil` draws a plain grey ring, as in `WristbandRing`.
    let style: BandStyle?
    var size: CGFloat = 44
    var pageColor: Color = .wbPaper

    var body: some View {
        WristbandRing(style: style, radiusX: size * 0.36, radiusY: size * 0.2, width: size * 0.15, pageColor: pageColor)
            .rotationEffect(.degrees(-10))
            .frame(width: size, height: size)
    }
}

// MARK: - The stack

/// Bands piled bottom to top, oldest first. They drop into place when the stack first shows,
/// a band added later drops on its own, and a tap makes the pile wobble.
struct WristbandTower: View {

    struct Band: Identifiable, Hashable {
        let id: UUID
        /// `nil` for a show the viewer wasn't at.
        let style: BandStyle?
    }

    /// Oldest first. Only the newest `limit` are drawn.
    let bands: [Band]
    var limit = 12
    var radiusX: CGFloat = 92
    var pageColor: Color = .wbPaper
    /// Drawn in white: the band that was just collected, on a page in its own colour.
    var highlighted: UUID? = nil
    /// Off for exported images, which are drawn in one pass.
    var dropsIn = true
    let label: String

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    @State private var hasLanded = false
    @State private var wobble = 0

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    private var scale: CGFloat { radiusX / 92 }
    private var gap: CGFloat { 17 * scale }

    // A hand-stacked look: each band sits a little off-centre and off-level.
    private static let nudges: [CGFloat] = [0, 5, -4, 3, -6, 4, -2, 6, -5, 2, -3, 5]
    private static let tilts: [Double] = [-3, 2.5, -2, 3.5, -1, 2, -3.5, 1.5, -2.5, 3, -1.5, 4]

    /// The leans don't cancel out, so this shift puts the middle of the pile back on the centre line.
    static func centring(seats: Range<Int>) -> CGFloat {
        let leans = seats.map { nudges[$0 % nudges.count] }
        guard let left = leans.min(), let right = leans.max() else { return 0 }
        return -(left + right) / 2
    }

    var body: some View {
        let shown = Array(bands.suffix(limit))
        // The offset into the full list keeps a band's lean when older ones fall out of view.
        let hidden = bands.count - shown.count
        let centring = Self.centring(seats: hidden..<bands.count) * scale
        ZStack(alignment: .bottom) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, band in
                ring(band, seat: hidden + index)
                    .offset(y: hasLanded || reduceMotion || !dropsIn ? 0 : -140 * scale)
                    .opacity(hasLanded || !dropsIn ? 1 : 0)
                    .animation(
                        Motion.resolved(Motion.arrival, reduceMotion: reduceMotion)
                            .delay(reduceMotion ? 0 : Double(index) * 0.045),
                        value: hasLanded
                    )
                    .offset(y: -gap * CGFloat(index))
                    .transition(reduceMotion ? .opacity : .offset(y: -160 * scale).combined(with: .opacity))
            }
        }
        .offset(x: centring)
        .padding(.top, gap * CGFloat(max(0, shown.count - 1)))
        .padding(.horizontal, 18 * scale)
        .padding(.vertical, 14 * scale)
        .wbAnimation(Motion.arrival, value: bands)
        .contentShape(.rect)
        .onTapGesture { wobble += 1 }
        .onAppear { hasLanded = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }

    private func ring(_ band: Band, seat: Int) -> some View {
        let lean: Double = seat.isMultiple(of: 2) ? 1 : -1
        return WristbandRing(
            style: band.style,
            radiusX: radiusX, radiusY: 30 * scale, width: 20 * scale,
            pageColor: pageColor,
            bandColor: band.id == highlighted ? .white : nil
        )
        .keyframeAnimator(initialValue: 0.0, trigger: wobble) { view, swing in
            view.rotationEffect(.degrees(swing * lean)).offset(x: swing * lean)
        } keyframes: { _ in
            SpringKeyframe(reduceMotion ? 0 : 5, duration: 0.12)
            SpringKeyframe(reduceMotion ? 0 : -3, duration: 0.14)
            SpringKeyframe(0, duration: 0.3)
        }
        .rotationEffect(.degrees(Self.tilts[seat % 12]))
        .offset(x: Self.nudges[seat % 12] * scale)
    }
}

#if DEBUG
private struct TowerPreview: View {
    @State private var count = 9
    private let ids = (0..<20).map { _ in UUID() }

    var body: some View {
        VStack(spacing: Spacing.xl) {
            WristbandTower(
                bands: ids.prefix(count).map { .init(id: $0, style: BandStyle(eventID: $0)) },
                label: "Your stack, \(count) shows"
            )
            Button("Add a band") { count = min(20, count + 1) }.buttonStyle(.wbFill)
            HStack {
                ForEach(BandStyle.Pattern.allCases, id: \.self) {
                    WristbandThumbnail(style: BandStyle(hue: .mint, pattern: $0))
                }
            }
        }
        .padding(Spacing.lg)
    }
}

#Preview("Tower") { TowerPreview() }
#Preview("Tower · Reduce Motion") { TowerPreview().environment(\.wbReduceMotion, true) }
#endif
