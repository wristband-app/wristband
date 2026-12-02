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
    /// Events to map items for the visible region. `viewWidth` is the map view's width in points.
    func items(for events: [ExploreEvent], region: MKCoordinateRegion, viewWidth: CGFloat) -> [ExploreMapItem]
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

    init(events: [ExploreEvent], latitude: Double, longitude: Double, isStacked: Bool) {
        let sorted = events.sorted { ($0.startsAt, $0.id.uuidString) < ($1.startsAt, $1.id.uuidString) }
        self.events = sorted
        self.latitude = latitude
        self.longitude = longitude
        self.isStacked = isStacked
        id = sorted.map(\.id.uuidString).sorted().joined(separator: ",")
    }

    var count: Int { events.count }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    /// "2 events at Rogers Place" when every member shares a venue, else "2 events here".
    var title: String { Self.title(for: events) }

    static func title(for events: [ExploreEvent]) -> String {
        let noun = events.count == 1 ? "1 event" : "\(events.count) events"
        let venues = Set(events.map(\.venueName))
        if venues.count == 1, let venue = venues.first { return "\(noun) at \(venue)" }
        return "\(noun) here"
    }

    /// "11 events", or the title when stacked.
    func accessibilityLabel() -> String { isStacked ? title : "\(count) events" }

    func accessibilityHint() -> String { isStacked ? "Double-tap to list them" : "Double-tap to zoom" }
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

    private struct Cell: Hashable { let column: Int; let row: Int }

    func items(for events: [ExploreEvent], region: MKCoordinateRegion, viewWidth: CGFloat) -> [ExploreMapItem] {
        let visibleWidth = region.span.longitudeDelta / 360 * MKMapSize.world.width
        guard viewWidth > 0, visibleWidth > 0 else { return events.map { .event($0) } }
        let cellMapPoints = Double(Self.cellSize) * visibleWidth / Double(viewWidth)

        var order: [Cell] = []
        var groups: [Cell: [(event: ExploreEvent, point: MKMapPoint)]] = [:]
        for event in events {
            let point = MKMapPoint(event.coordinate)
            let cell = Cell(column: Int((point.x / cellMapPoints).rounded(.down)), row: Int((point.y / cellMapPoints).rounded(.down)))
            if groups[cell] == nil { order.append(cell) }
            groups[cell, default: []].append((event, point))
        }

        return order.compactMap { cell in
            guard let members = groups[cell] else { return nil }
            guard members.count > 1 else { return .event(members[0].event) }
            let mean = MKMapPoint(
                x: members.map(\.point.x).reduce(0, +) / Double(members.count),
                y: members.map(\.point.y).reduce(0, +) / Double(members.count)
            )
            let center = mean.coordinate
            return .cluster(ExploreCluster(
                events: members.map(\.event), latitude: center.latitude, longitude: center.longitude,
                isStacked: isStacked(members.map(\.point), viewWidth: viewWidth, latitude: center.latitude)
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

    /// Stacked when, at the closest zoom a tap produces, the members' larger dimension is still under one cell.
    private func isStacked(_ points: [MKMapPoint], viewWidth: CGFloat, latitude: Double) -> Bool {
        let closestVisibleWidth = Self.minimumZoomWidthMeters * MKMapPointsPerMeterAtLatitude(latitude)
        let cellAtClosestZoom = Double(Self.cellSize) * closestVisibleWidth / Double(viewWidth)
        let bounds = Self.bounds(of: points)
        return max(bounds.width, bounds.height) < cellAtClosestZoom
    }

    private static func bounds(of points: [MKMapPoint]) -> MKMapRect {
        points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize(width: 0, height: 0))) }
    }
}
