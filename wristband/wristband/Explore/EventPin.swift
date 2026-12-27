//
//  EventPin.swift
//  wristband
//
//  An Explore map pin: a capsule in the show's colour with the day in a white disc. Selected, it
//  stretches to show the name. Design: design/v8/Explore.dc.html. VoiceOver reads the full date.
//

import SwiftUI

// MARK: - EventPin

struct EventPin: View {

    let event: ExploreEvent
    let isSelected: Bool
    /// Replaces the name in the selected label (artist results: "Aug 13 · You were there").
    var label: String? = nil

    private static let discDiameter: CGFloat = 34
    private static let ringWidth: CGFloat = 3
    private static let labelMaxWidth: CGFloat = 110

    var body: some View {
        HStack(spacing: 6) {
            Text(event.dateChipDay())
                .wbType(.tileDay)
                .frame(width: Self.discDiameter, height: Self.discDiameter)
                .background(Color.white, in: .circle)
            if isSelected {
                Text(label ?? event.name)
                    .wbType(.pinLabel)
                    .lineLimit(1)
                    .frame(maxWidth: Self.labelMaxWidth)
                    .fixedSize()
                    .padding(.trailing, Spacing.xs)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(Color.wbInk)
        .padding(Spacing.xxs)
        .background(BandStyle(eventID: event.id).color, in: .capsule)
        .padding(Self.ringWidth)
        .background {
            Capsule()
                .fill(Color.white)
                .shadow(color: Color.wbInk.opacity(0.22), radius: 8, y: 4)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .wbMotionScale(isSelected ? 1.08 : 1, anchor: .bottom)
        .wbAnimation(Motion.arrival, value: isSelected)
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
