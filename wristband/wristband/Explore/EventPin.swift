//
//  EventPin.swift
//  wristband
//
//  An Explore map pin (issue #154): a photo disc with a ring and a tail. Selected, it grows, turns
//  orange and shows the event name in a capsule. Unselected pins have no label (user decision
//  2026-12-02; the spec's start-time label is dropped, VoiceOver still reads the time).
//  Source: docs/design/explore/V6ExploreEvent.dc.html lines 53-55 and 159-163.
//
//  The label hangs below the tail tip without taking layout space, so the tip sits on the
//  coordinate when the annotation anchors at `.bottom`.
//

import SwiftUI

// MARK: - EventPin

struct EventPin: View {

    let event: ExploreEvent
    let isSelected: Bool
    /// Replaces the name in the selected label (artist results: "Aug 13 · You were there").
    var label: String? = nil

    // V6ExploreEvent line 160: disc 42 / 56
    private static let discDiameter: CGFloat = 42
    private static let selectedDiscDiameter: CGFloat = 56
    // line 161: 3px ring, 12x8 tail, 1px gap above it
    private static let ringWidth: CGFloat = 3
    private static let tailWidth: CGFloat = 12
    private static let tailHeight: CGFloat = 8
    private static let tailGap: CGFloat = 1
    // line 162: label 22pt tall, 8pt padding, 160pt max name width, 4pt gap under the tail
    private static let labelHeight: CGFloat = 22
    private static let labelPadding: CGFloat = 8
    private static let labelMaxWidth: CGFloat = 160
    private static let labelGap: CGFloat = 4
    // line 161: disc shadow ink 0.28 / r6 / y4; label shadow ink 0.18 / r3 / y2
    private static let discShadowOpacity = 0.28
    private static let discShadowRadius: CGFloat = 6
    private static let discShadowY: CGFloat = 4
    private static let labelShadowOpacity = 0.18
    private static let labelShadowRadius: CGFloat = 3
    private static let labelShadowY: CGFloat = 2

    private var diameter: CGFloat { isSelected ? Self.selectedDiscDiameter : Self.discDiameter }
    private var ringColor: Color { isSelected ? .wbOrange : .wbPaper }

    var body: some View {
        VStack(spacing: Self.tailGap) {
            disc
            PinTail()
                .fill(ringColor)
                .frame(width: Self.tailWidth, height: Self.tailHeight)
        }
        .overlay(alignment: .bottom) {
            if isSelected {
                labelView
                    .alignmentGuide(.bottom) { $0[.top] - Self.labelGap }
            }
        }
        .wbAnimation(Motion.standard, value: isSelected)
    }

    private var disc: some View {
        ZStack {
            Circle().fill(
                EllipticalGradient(
                    stops: [
                        .init(color: .wbPosterGlow, location: 0),
                        .init(color: .wbPosterMid, location: 0.6),
                        .init(color: .wbInk, location: 1),
                    ],
                    center: UnitPoint(x: 0.3, y: 0.18)
                )
            )
            if let url = event.pinImageURL {
                ExploreArtwork(event: event, url: url) { phase in
                    phase.image?.resizable().scaledToFill()
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .background {
            Circle()
                .fill(ringColor)
                .padding(-Self.ringWidth)
                .shadow(
                    color: Color.wbInk.opacity(Self.discShadowOpacity),
                    radius: Self.discShadowRadius, y: Self.discShadowY
                )
        }
    }

    private var labelView: some View {
        Text(label ?? event.name)
            .wbType(.pinLabel)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .foregroundStyle(Color.wbPaper)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, Self.labelPadding)
            .frame(minHeight: Self.labelHeight)
            .background(Color.wbInk, in: Capsule())
            .shadow(
                color: Color.wbInk.opacity(Self.labelShadowOpacity),
                radius: Self.labelShadowRadius, y: Self.labelShadowY
            )
            // Proposes the 160 pt cap (plus padding) so a long name tail-truncates there; the
            // capsule above still hugs short names.
            .frame(width: Self.labelMaxWidth + 2 * Self.labelPadding)
    }
}

// MARK: - PinTail

/// The downward triangle under the disc.
private struct PinTail: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

// MARK: - Previews

#if DEBUG
private enum PinPreviewURL {
    /// A local file stands in for the public Storage URL.
    static let local: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pin-preview.png")
        try? PreviewImage.sample.pngData()?.write(to: url)
        return url
    }()
}

private func previewPins(thumbURL: URL?, name: String = "Night Fever") -> some View {
    var event = ExploreFixtures.nightFever
    event = ExploreEvent(
        id: event.id, name: name, category: event.category, venueName: event.venueName,
        latitude: event.latitude, longitude: event.longitude, startsAt: event.startsAt, thumbURL: thumbURL
    )
    return HStack(alignment: .top, spacing: Spacing.xxl) {
        EventPin(event: event, isSelected: false)
        EventPin(event: event, isSelected: true)
    }
    .padding(.top, Spacing.xl)
    .padding(.bottom, Spacing.xxl)
    .padding(.horizontal, Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("EventPin · placeholder") {
    previewPins(thumbURL: nil)
}

#Preview("EventPin · image") {
    previewPins(thumbURL: PinPreviewURL.local)
}

#Preview("EventPin · long name") {
    previewPins(thumbURL: nil, name: "The Very Long Named Winter Light Festival Opening Night")
}

#Preview("EventPin · results label") {
    HStack(alignment: .top, spacing: Spacing.xxl) {
        EventPin(event: ExploreFixtures.nightFever, isSelected: true, label: "Aug 13 · You were there")
        EventPin(event: ExploreFixtures.nightFever, isSelected: true, label: "Aug 16")
    }
    .padding(.top, Spacing.xl)
    .padding(.bottom, Spacing.xxl)
    .padding(.horizontal, Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("EventPin · AX3") {
    previewPins(thumbURL: nil)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
