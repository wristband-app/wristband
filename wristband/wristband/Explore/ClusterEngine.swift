//
//  ClusterEngine.swift
//  wristband
//
//  Client-side map clustering for Explore (issue #157, EXPLORE_SPEC §5). Pure: no SwiftUI. Events
//  are projected to Web Mercator map points and grouped on a square grid anchored at the map-point
//  origin, so panning without zooming never changes the grouping. The protocol is the seam for an
//  `MKMapView`-based engine later.
//

import CoreLocation
import MapKit

// MARK: - Types

protocol ClusterEngine: Sendable {
    /// Events to map items for the visible region. `viewWidth` is the map view's width in points. `labelledPins` is
    /// true when every lone pin is drawn in the selected style with its label (artist results), which is far wider.
    func items(for events: [ExploreEvent], region: MKCoordinateRegion, viewWidth: CGFloat, labelledPins: Bool) -> [ExploreMapItem]
    /// Where a cluster tap moves the camera.
    func zoomRect(for cluster: ExploreCluster) -> MKMapRect
}

struct ExploreCluster: Identifiable, Hashable, Sendable {
    /// Sorted by start time, then id.
    let events: [ExploreEvent]
    /// The mean map point of the members, as a coordinate (doubles, because the CoreLocation type isn't Hashable).
    let latitude: Double
    let longitude: Double
    /// True when zooming can't pull the members apart (same venue or a few metres).
    let isStacked: Bool
    /// The sorted member ids, so it doesn't depend on input order.
    let id: String
    /// What the members are called: "event", or "date" in artist results.
    let noun: String

    init(events: [ExploreEvent], latitude: Double, longitude: Double, isStacked: Bool, noun: String = "event") {
        let sorted = events.sorted { ($0.startsAt, $0.id.uuidString) < ($1.startsAt, $1.id.uuidString) }
        self.events = sorted
        self.latitude = latitude
        self.longitude = longitude
        self.isStacked = isStacked
        self.noun = noun
        id = sorted.map(\.id.uuidString).sorted().joined(separator: ",")
    }

    var count: Int { events.count }

    func featuredEvent(following artists: Set<String>, excluding failed: Set<URL> = []) -> ExploreEvent? {
        // Members are already ordered by date and ID. Keep the first show on ties.
        var winner: ExploreEvent?
        var best = (-1, 0, 0)
        for event in events {
            guard let url = event.pinImageURL else { continue }
            if failed.contains(url) {
                guard let alternate = event.alternateImageURL(after: url), !failed.contains(alternate) else { continue }
            }
            let followed = event.artistName.map { artists.contains($0.lowercased()) } ?? false
            let rank = (followed ? 1 : 0, event.friendsGoingCount, event.friendsInterestedCount)
            if rank > best {
                winner = event
                best = rank
            }
        }
        return winner
    }

    /// Spend at most one additional request after both sizes of the featured photo fail.
    func backupImageURL(after event: ExploreEvent, following artists: Set<String>) -> URL? {
        let failed = Set([event.thumbURL, event.imageURL].compactMap { $0 })
        guard let backup = featuredEvent(following: artists, excluding: failed),
              let url = backup.pinImageURL else { return nil }
        return failed.contains(url) ? backup.alternateImageURL(after: url) : url
    }

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    /// "2 events at Rogers Place" when every member shares a venue, else "2 events here".
    var title: String { Self.title(for: events, noun: noun) }

    static func title(for events: [ExploreEvent], noun: String = "event") -> String {
        let counted = events.count == 1 ? "1 \(noun)" : "\(events.count) \(noun)s"
        let venues = Set(events.map(\.venueName))
        if venues.count == 1, let venue = venues.first { return "\(counted) at \(venue)" }
        return "\(counted) here"
    }

    /// "11 events", or the title when stacked.
    func accessibilityLabel() -> String { isStacked ? title : "\(count) \(noun)s" }

    func accessibilityHint() -> String { isStacked ? "Lists these \(noun)s" : "Zooms in" }
}

extension ClusterEngine {
    func items(for events: [ExploreEvent], region: MKCoordinateRegion, viewWidth: CGFloat) -> [ExploreMapItem] {
        items(for: events, region: region, viewWidth: viewWidth, labelledPins: false)
    }
}

enum ExploreMapItem: Identifiable, Hashable, Sendable {
    case event(ExploreEvent)
    case cluster(ExploreCluster)

    var id: String {
        switch self {
        case .event(let event): "e-\(event.id.uuidString)"
        case .cluster(let cluster): "c-\(cluster.id)"
        }
    }
}

/// The map's selection value: pins and clusters are both tagged.
enum ExploreMapSelection: Hashable {
    case event(UUID)
    case cluster(String)
}

// MARK: - GridClusterEngine

struct GridClusterEngine: ClusterEngine {

    /// EXPLORE_SPEC §5: grid cell size in points.
    static let cellSize: CGFloat = 56
    static let minimumZoomWidthMeters = 400.0
    static let zoomPaddingShare = 0.5
    // On-screen footprints in points, so markers never overlap: the cluster capsule (87pt wide at the
    // default type size, about 130pt at its accessibility1 cap, so sized for the cap), the pin (42pt disc plus ring, 62pt with its
    // tail, anchored at the bottom) and a margin between neighbours.
    static let clusterFootprint = CGSize(width: 136, height: 44)
    static let pinFootprint = CGSize(width: 48, height: 62)
    // A labelled pin (the selected style: 56pt disc, ring, tail, then the ink label capsule hanging below the tip).
    // Wide: the label's 176pt frame. Tall: disc, ring, gap and tail above the tip; the 4pt gap and a label capped at
    // its accessibility1 size (about 32pt) below it.
    static let labelledPinFootprint = CGSize(width: 176, height: 71)
    static let labelledPinDrop: CGFloat = 36
    static let footprintMargin: CGFloat = 4

    private struct Cell: Hashable { let column: Int; let row: Int }

    func items(for events: [ExploreEvent], region: MKCoordinateRegion, viewWidth: CGFloat, labelledPins: Bool) -> [ExploreMapItem] {
        let visibleWidth = region.span.longitudeDelta / 360 * MKMapSize.world.width
        guard viewWidth > 0, visibleWidth > 0 else { return events.map { .event($0) } }
        let cellMapPoints = Double(Self.cellSize) * visibleWidth / Double(viewWidth)

        typealias Member = (event: ExploreEvent, point: MKMapPoint)
        var order: [Cell] = []
        var groups: [Cell: [Member]] = [:]
        for event in events {
            let point = MKMapPoint(event.coordinate)
            let cell = Cell(column: Int((point.x / cellMapPoints).rounded(.down)), row: Int((point.y / cellMapPoints).rounded(.down)))
            if groups[cell] == nil { order.append(cell) }
            groups[cell, default: []].append((event, point))
        }

        let mapPointsPerScreenPoint = visibleWidth / Double(viewWidth)
        var merged = order.compactMap { groups[$0] }
        // A cell is square but a capsule is wider than one, so fold any markers whose footprints overlap.
        // Rects are computed once and only the grown marker's is recomputed: this runs on the main
        // actor whenever the map's inputs change, so each comparison must not allocate.
        var rects = merged.map { Self.footprint(of: $0, scale: mapPointsPerScreenPoint, labelled: labelledPins) }
        var first = 0
        while first < merged.count {
            var grew = false
            var second = first + 1
            while second < merged.count {
                if rects[first].intersects(rects[second]) {
                    merged[first] += merged[second]
                    merged.remove(at: second)
                    rects.remove(at: second)
                    rects[first] = Self.footprint(of: merged[first], scale: mapPointsPerScreenPoint, labelled: labelledPins)
                    grew = true
                    second = first + 1
                } else {
                    second += 1
                }
            }
            // A grown marker moved, so it may now overlap one already passed.
            first = grew ? 0 : first + 1
        }

        return merged.map { members in
            guard members.count > 1 else { return .event(members[0].event) }
            let center = Self.mean(of: members.map(\.point)).coordinate
            return .cluster(ExploreCluster(
                events: members.map(\.event), latitude: center.latitude, longitude: center.longitude,
                isStacked: isStacked(members.map(\.point), viewWidth: viewWidth, latitude: center.latitude),
                noun: labelledPins ? "date" : "event"
            ))
        }
    }

    func zoomRect(for cluster: ExploreCluster) -> MKMapRect {
        let bounds = Self.bounds(of: cluster.events.map { MKMapPoint($0.coordinate) })
        let padded = bounds.insetBy(dx: -bounds.width * Self.zoomPaddingShare, dy: -bounds.height * Self.zoomPaddingShare)
        let minimum = Self.minimumZoomWidthMeters * MKMapPointsPerMeterAtLatitude(cluster.latitude)
        let width = max(padded.width, minimum)
        let height = max(padded.height, minimum)
        return MKMapRect(x: padded.midX - width / 2, y: padded.midY - height / 2, width: width, height: height)
    }

    /// Stacked when, at the closest zoom a tap produces, the members would still share a capsule footprint.
    // shortcut: a chain of members each under a footprint apart can keep merging after a zoom; fine for
    // venue-sized spreads, revisit if a tap ever fails to split a long chain.
    private func isStacked(_ points: [MKMapPoint], viewWidth: CGFloat, latitude: Double) -> Bool {
        let closestVisibleWidth = Self.minimumZoomWidthMeters * MKMapPointsPerMeterAtLatitude(latitude)
        let footprintWidth = Self.clusterFootprint.width + Self.footprintMargin
        let mergeDistance = Double(footprintWidth) * closestVisibleWidth / Double(viewWidth)
        let bounds = Self.bounds(of: points)
        return max(bounds.width, bounds.height) < mergeDistance
    }

    private static func mean(of points: [MKMapPoint]) -> MKMapPoint {
        MKMapPoint(x: points.map(\.x).reduce(0, +) / Double(points.count), y: points.map(\.y).reduce(0, +) / Double(points.count))
    }

    /// The marker's screen rectangle in points, grown by half the margin on each side.
    private static func footprint(of members: [(event: ExploreEvent, point: MKMapPoint)], scale: Double, labelled: Bool) -> CGRect {
        let center = mean(of: members.map(\.point))
        let x = center.x / scale, y = center.y / scale
        if labelled, members.count == 1 {
            let size = labelledPinFootprint
            return CGRect(x: x - Double(size.width) / 2, y: y - Double(size.height), width: Double(size.width), height: Double(size.height + labelledPinDrop))
                .insetBy(dx: -Double(footprintMargin) / 2, dy: -Double(footprintMargin) / 2)
        }
        let size = members.count > 1 ? clusterFootprint : pinFootprint
        // A capsule is centred on its coordinate; a pin hangs above it.
        let top = members.count > 1 ? y - Double(size.height) / 2 : y - Double(size.height)
        return CGRect(x: x - Double(size.width) / 2, y: top, width: Double(size.width), height: Double(size.height))
            .insetBy(dx: -Double(footprintMargin) / 2, dy: -Double(footprintMargin) / 2)
    }

    private static func bounds(of points: [MKMapPoint]) -> MKMapRect {
        points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0))) }
    }
}
