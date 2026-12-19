//
//  ClusterPin.swift
//  wristband
//
//  A map cluster (issue #157): a featured photo and remaining count, or a total. Source:
//  docs/design/explore/V6Explore.dc.html line 51. The capsule is 32pt tall; a 6pt pad above and below
//  makes the 44pt hit area. Its type stops growing at accessibility1 so it can't cover the map.
//

import SwiftUI

struct ClusterPin: View {

    let cluster: ExploreCluster
    var followedArtists: Set<String> = []
    let onSelect: () -> Void

    // V6Explore line 51: capsule 32 tall, 6 leading / 12 trailing, 6 gap, 22 count circle, shadow ink 0.18 / r10 / y3
    fileprivate static let capsuleHeight: CGFloat = 32
    fileprivate static let leadingPadding: CGFloat = 6
    fileprivate static let trailingPadding: CGFloat = 12
    fileprivate static let gap: CGFloat = 6
    fileprivate static let shadowOpacity = 0.18
    fileprivate static let shadowRadius: CGFloat = 10
    fileprivate static let shadowY: CGFloat = 3
    private static let hitAreaPadding = (Spacing.touchTarget - capsuleHeight) / 2

    var body: some View {
        // The cap wraps the capsule, so its @ScaledMetric reads the capped size too.
        ClusterCapsule(cluster: cluster, followedArtists: followedArtists)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: GridClusterEngine.clusterFootprint.width)
            .padding(.vertical, Self.hitAreaPadding)
            .contentShape(Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(cluster.accessibilityLabel())
            .accessibilityHint(cluster.accessibilityHint())
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onSelect)
    }
}

// MARK: - ClusterCapsule

private struct ClusterCapsule: View {

    let cluster: ExploreCluster
    let followedArtists: Set<String>

    // V6Explore line 51: capsule 32 tall, 6 leading / 12 trailing, 6 gap, 22 count circle, shadow ink 0.18 / r10 / y3
    @ScaledMetric(relativeTo: .caption2) private var countDiameter: CGFloat = 22

    var body: some View {
        Group {
            if let event = cluster.featuredEvent(following: followedArtists), let url = event.pinImageURL {
                ExploreArtwork(event: event, url: url) { phase in
                    if case .failure = phase,
                       let backup = cluster.backupImageURL(after: event, following: followedArtists) {
                        AsyncImage(url: backup) { result in
                            label(for: result)
                        }
                        .id(backup)
                    } else {
                        label(for: phase)
                    }
                }
            } else {
                total
            }
        }
        .padding(.leading, ClusterPin.leadingPadding)
        .padding(.trailing, ClusterPin.trailingPadding)
        .frame(minHeight: ClusterPin.capsuleHeight)
        .background(Capsule().fill(Color.wbPaper))
        .shadow(color: Color.wbInk.opacity(ClusterPin.shadowOpacity), radius: ClusterPin.shadowRadius, y: ClusterPin.shadowY)
    }

    @ViewBuilder
    private func label(for phase: AsyncImagePhase) -> some View {
        if let image = phase.image {
            HStack(spacing: ClusterPin.gap) {
                image.resizable().scaledToFill()
                    .frame(width: Spacing.xxl, height: Spacing.xxl)
                    .clipShape(Circle())
                ViewThatFits(in: .horizontal) {
                    Text("+\(cluster.count - 1) more").fixedSize()
                    Text("+\(cluster.count - 1)")
                }
                .wbType(.metaStrong)
                .foregroundStyle(Color.wbInk)
                .lineLimit(1)
            }
        } else {
            total
        }
    }

    private var total: some View {
        HStack(spacing: ClusterPin.gap) {
            Text("\(cluster.count)")
                .wbType(.clusterCount)
                .foregroundStyle(Color.wbPaper)
                .frame(minWidth: countDiameter, minHeight: countDiameter)
                .background(Capsule().fill(Color.wbInk))
            Text("\(cluster.noun)s")
                .wbType(.metaStrong)
                .foregroundStyle(Color.wbInk)
                .lineLimit(1)
        }
    }
}

// MARK: - Previews

#if DEBUG
private func previewCluster(count: Int, stacked: Bool = false) -> ExploreCluster {
    let base = ExploreFixtures.nightFever
    var members = (0..<count).map { _ in
        ExploreEvent(
            id: UUID(), name: base.name, category: base.category, venueName: base.venueName,
            latitude: base.latitude, longitude: base.longitude, startsAt: base.startsAt
        )
    }
    if count == 8 {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cluster-preview.png")
        try? PreviewImage.sample.pngData()?.write(to: url)
        members[0].thumbURL = url
    }
    return ExploreCluster(events: members, latitude: base.latitude, longitude: base.longitude, isStacked: stacked)
}

private func previewPins() -> some View {
    HStack(spacing: Spacing.lg) {
        ClusterPin(cluster: previewCluster(count: 8), onSelect: {})
        ClusterPin(cluster: previewCluster(count: 11), onSelect: {})
        ClusterPin(cluster: previewCluster(count: 100), onSelect: {})
    }
    .padding(Spacing.xl)
    .background(Color.wbFill)
}

#Preview("ClusterPin · 8, 11, 100") {
    previewPins()
}

#Preview("ClusterPin · AX3") {
    previewPins().environment(\.dynamicTypeSize, .accessibility3)
}
#endif
