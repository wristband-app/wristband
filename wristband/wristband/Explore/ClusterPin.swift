//
//  ClusterPin.swift
//  wristband
//
//  A map cluster (issue #157): a white capsule with an ink count circle and "events". Source:
//  docs/design/explore/V6Explore.dc.html line 51. The capsule is 32pt tall; a 6pt pad above and below
//  makes the 44pt hit area. Its type stops growing at accessibility1 so it can't cover the map.
//

import SwiftUI

struct ClusterPin: View {

    let cluster: ExploreCluster
    let onSelect: () -> Void

    // V6Explore line 51: capsule 32 tall, 6 leading / 12 trailing, 6 gap, 22 count circle, shadow ink 0.18 / r10 / y3
    private static let capsuleHeight: CGFloat = 32
    private static let leadingPadding: CGFloat = 6
    private static let trailingPadding: CGFloat = 12
    private static let gap: CGFloat = 6
    private static let shadowOpacity = 0.18
    private static let shadowRadius: CGFloat = 10
    private static let shadowY: CGFloat = 3
    private static let hitAreaPadding = (Spacing.touchTarget - capsuleHeight) / 2

    @ScaledMetric(relativeTo: .caption2) private var countDiameter: CGFloat = 22

    var body: some View {
        HStack(spacing: Self.gap) {
            Text("\(cluster.count)")
                .wbType(.clusterCount)
                .foregroundStyle(Color.wbPaper)
                .frame(minWidth: countDiameter, minHeight: countDiameter)
                .background(Circle().fill(Color.wbInk))
            Text("events")
                .wbType(.metaStrong)
                .foregroundStyle(Color.wbInk)
                .lineLimit(1)
        }
        .padding(.leading, Self.leadingPadding)
        .padding(.trailing, Self.trailingPadding)
        .frame(minHeight: Self.capsuleHeight)
        .background(Capsule().fill(Color.wbPaper))
        .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.vertical, Self.hitAreaPadding)
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cluster.accessibilityLabel())
        .accessibilityHint(cluster.accessibilityHint())
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onSelect)
    }
}

// MARK: - Previews

#if DEBUG
private func previewCluster(count: Int, stacked: Bool = false) -> ExploreCluster {
    let base = ExploreFixtures.nightFever
    let members = (0..<count).map { _ in
        ExploreEvent(
            id: UUID(), name: base.name, category: base.category, venueName: base.venueName,
            latitude: base.latitude, longitude: base.longitude, startsAt: base.startsAt
        )
    }
    return ExploreCluster(events: members, latitude: base.latitude, longitude: base.longitude, isStacked: stacked)
}

private func previewPins() -> some View {
    HStack(spacing: Spacing.lg) {
        ClusterPin(cluster: previewCluster(count: 6), onSelect: {})
        ClusterPin(cluster: previewCluster(count: 11), onSelect: {})
        ClusterPin(cluster: previewCluster(count: 100), onSelect: {})
    }
    .padding(Spacing.xl)
    .background(Color.wbFill)
}

#Preview("ClusterPin · 6, 11, 100") {
    previewPins()
}

#Preview("ClusterPin · AX3") {
    previewPins().environment(\.dynamicTypeSize, .accessibility3)
}
#endif
