//
//  GridClusterEngineTests.swift
//  wristbandTests
//
//  Grid clustering for the Explore map (issue #157): grouping, the stacked rule, zoom rect and ids.
//

import Testing
import CoreLocation
import Foundation
import MapKit
@testable import wristband

@MainActor
@Suite("GridClusterEngine")
struct GridClusterEngineTests {

    private let engine = GridClusterEngine()
    private let viewWidth: CGFloat = 393
    private let city = ExploreViewModel.edmontonRegion

    @Test func clusterFeaturesEarliestPhotoWithoutDroppingOtherShows() throws {
        let point = cellCentre(city)
        let missing = event(at: point)
        var early = event(at: point, minutes: 1)
        early.imageURL = URL(string: "https://example.org/early.jpg")
        var late = event(at: point, minutes: 2)
        late.thumbURL = URL(string: "https://example.org/late.jpg")
        let expected = try #require(early.imageURL)
        for members in [[late, missing, early], [early, late, missing]] {
            let cluster = ExploreCluster(events: members, latitude: 0, longitude: 0, isStacked: true)
            #expect(cluster.featuredEvent(following: [])?.pinImageURL == expected)
            #expect(cluster.events.map(\.id) == [missing.id, early.id, late.id])
            #expect(cluster.count == 3)
        }
        let empty = ExploreCluster(events: [missing, event(at: point)], latitude: 0, longitude: 0, isStacked: true)
        #expect(empty.featuredEvent(following: []) == nil)
    }

    @Test func clusterPhotoUsesFollowsThenAttendanceWithinFilteredMembers() {
        let point = cellCentre(city)
        var early = event(at: point)
        early.artistName = "First"
        early.imageURL = URL(fileURLWithPath: "/first.jpg")
        var popular = event(at: point, minutes: 10)
        popular.artistName = "Local Band"
        popular.friendsGoingCount = 3
        popular.thumbURL = URL(fileURLWithPath: "/popular.jpg")
        var missing = event(at: point, minutes: 20)
        missing.artistName = "First"
        missing.friendsGoingCount = 8
        let cluster = ExploreCluster(events: [popular, missing, early], latitude: 0, longitude: 0, isStacked: true)
        #expect(cluster.featuredEvent(following: [])?.id == popular.id)
        #expect(cluster.featuredEvent(following: ["first"])?.id == early.id)
        #expect(cluster.featuredEvent(following: ["first", "local band"])?.id == popular.id)
        #expect(cluster.events.map(\.id) == [early.id, popular.id, missing.id])
        let filtered = ExploreCluster(events: [missing, popular], latitude: 0, longitude: 0, isStacked: true)
        #expect(filtered.featuredEvent(following: ["first"])?.id == popular.id)
        #expect(filtered.count == 2)
    }

    @Test func backupSkipsFailedSizesAndRanksRemainingArtwork() {
        let point = cellCentre(city)
        var featured = event(at: point)
        featured.thumbURL = URL(fileURLWithPath: "/broken-thumb.jpg")
        featured.imageURL = URL(fileURLWithPath: "/broken.jpg")
        var duplicate = event(at: point, minutes: 1)
        duplicate.thumbURL = featured.imageURL
        duplicate.imageURL = featured.thumbURL
        var popular = event(at: point, minutes: 2)
        popular.friendsGoingCount = 4
        popular.thumbURL = URL(fileURLWithPath: "/popular.jpg")
        var followed = event(at: point, minutes: 3)
        followed.artistName = "First"
        followed.thumbURL = featured.thumbURL
        followed.imageURL = URL(fileURLWithPath: "/working.jpg")
        let cluster = ExploreCluster(events: [featured, duplicate, popular, followed],
                                     latitude: 0, longitude: 0, isStacked: true)
        #expect(cluster.backupImageURL(after: featured, following: []) == popular.thumbURL)
        #expect(cluster.backupImageURL(after: featured, following: ["first"]) == followed.imageURL)
        let exhausted = ExploreCluster(events: [featured, duplicate], latitude: 0, longitude: 0, isStacked: true)
        #expect(exhausted.backupImageURL(after: featured, following: []) == nil)
    }

    /// Map points per screen point at a region's scale.
    private func pointsPerScreenPoint(_ region: MKCoordinateRegion) -> Double {
        region.span.longitudeDelta / 360 * MKMapSize.world.width / Double(viewWidth)
    }

    /// The middle of a grid cell, so offsets from it can't cross a cell edge.
    private func cellCentre(_ region: MKCoordinateRegion) -> MKMapPoint {
        let cell = Double(GridClusterEngine.cellSize) * pointsPerScreenPoint(region)
        let origin = MKMapPoint(region.center)
        return MKMapPoint(x: (origin.x / cell).rounded(.down) * cell + cell / 2, y: (origin.y / cell).rounded(.down) * cell + cell / 2)
    }

    private func event(
        at point: MKMapPoint, venue: String = "Venue", minutes: Int = 0, id: UUID = UUID()
    ) -> ExploreEvent {
        let coordinate = point.coordinate
        return ExploreEvent(
            id: id, name: "Show", category: .concert, venueName: venue,
            latitude: coordinate.latitude, longitude: coordinate.longitude,
            startsAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(minutes) * 60)
        )
    }

    private func shifted(_ point: MKMapPoint, screenPoints dx: Double, _ dy: Double = 0, in region: MKCoordinateRegion) -> MKMapPoint {
        let scale = pointsPerScreenPoint(region)
        return MKMapPoint(x: point.x + dx * scale, y: point.y + dy * scale)
    }

    private func clusters(_ items: [ExploreMapItem]) -> [ExploreCluster] {
        items.compactMap { if case .cluster(let cluster) = $0 { cluster } else { nil } }
    }

    private func plainEvents(_ items: [ExploreMapItem]) -> [ExploreEvent] {
        items.compactMap { if case .event(let event) = $0 { event } else { nil } }
    }

    // MARK: Grouping

    @Test func noEventsGiveNoItems() {
        #expect(engine.items(for: [], region: city, viewWidth: viewWidth).isEmpty)
    }

    @Test func oneEventStaysAPin() {
        let single = event(at: cellCentre(city))
        #expect(engine.items(for: [single], region: city, viewWidth: viewWidth) == [.event(single)])
    }

    @Test func eventsMoreThanTwoCellsApartStaySeparate() {
        let centre = cellCentre(city)
        let a = event(at: centre)
        let b = event(at: shifted(centre, screenPoints: 2.5 * Double(GridClusterEngine.cellSize), in: city))
        let items = engine.items(for: [a, b], region: city, viewWidth: viewWidth)
        #expect(plainEvents(items).count == 2)
        #expect(clusters(items).isEmpty)
    }

    @Test func eventsTenPointsApartMergeAtTheirMeanCoordinate() throws {
        let centre = cellCentre(city)
        let a = event(at: shifted(centre, screenPoints: -5, in: city))
        let b = event(at: shifted(centre, screenPoints: 5, in: city))
        let cluster = try #require(clusters(engine.items(for: [a, b], region: city, viewWidth: viewWidth)).first)
        #expect(cluster.count == 2)
        #expect(abs(cluster.latitude - centre.coordinate.latitude) < 1e-6)
        #expect(abs(cluster.longitude - centre.coordinate.longitude) < 1e-6)
    }

    @Test func threeEventsGiveOneClusterAndOnePin() {
        let centre = cellCentre(city)
        let near = [event(at: centre), event(at: shifted(centre, screenPoints: 4, in: city))]
        let far = event(at: shifted(centre, screenPoints: 200, in: city))
        let items = engine.items(for: near + [far], region: city, viewWidth: viewWidth)
        #expect(clusters(items).count == 1)
        #expect(plainEvents(items) == [far])
    }

    @Test func movingTheCameraByLessThanACellKeepsTheGrouping() {
        let centre = cellCentre(city)
        let events = [event(at: centre), event(at: shifted(centre, screenPoints: 4, in: city)), event(at: shifted(centre, screenPoints: 200, in: city))]
        var panned = city
        panned.center.longitude += 0.01
        panned.center.latitude -= 0.01
        let before = engine.items(for: events, region: city, viewWidth: viewWidth).map(\.id)
        let after = engine.items(for: events, region: panned, viewWidth: viewWidth).map(\.id)
        #expect(before == after)
    }

    @Test func noWidthLeavesEveryEventAPin() {
        let centre = cellCentre(city)
        let events = [event(at: centre), event(at: centre)]
        #expect(plainEvents(engine.items(for: events, region: city, viewWidth: 0)).count == 2)
    }

    // MARK: Stacked rule

    @Test func sameCoordinatesStayStackedAtCityZoomAndAtMaximumZoom() throws {
        let point = cellCentre(city)
        let pair = [event(at: point), event(at: point)]
        let closeRegion = MKCoordinateRegion(
            center: point.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.0005, longitudeDelta: 0.0005)
        )
        for region in [city, closeRegion] {
            let cluster = try #require(clusters(engine.items(for: pair, region: region, viewWidth: viewWidth)).first)
            #expect(cluster.isStacked)
        }
    }

    @Test func membersFiveMetresApartAreStacked() throws {
        let centre = cellCentre(city)
        let fiveMetres = 5 * MKMapPointsPerMeterAtLatitude(centre.coordinate.latitude)
        let pair = [event(at: centre), event(at: MKMapPoint(x: centre.x + fiveMetres, y: centre.y))]
        let cluster = try #require(clusters(engine.items(for: pair, region: city, viewWidth: viewWidth)).first)
        #expect(cluster.isStacked)
    }

    @Test func membersThreeHundredMetresApartAreNotStackedAndTheZoomRectSeparatesThem() throws {
        let centre = cellCentre(city)
        let metre = MKMapPointsPerMeterAtLatitude(centre.coordinate.latitude)
        let a = MKMapPoint(x: centre.x, y: centre.y - 150 * metre)
        let b = MKMapPoint(x: centre.x, y: centre.y + 150 * metre)
        let cluster = try #require(clusters(engine.items(for: [event(at: a), event(at: b)], region: city, viewWidth: viewWidth)).first)
        #expect(!cluster.isStacked)

        let rect = engine.zoomRect(for: cluster)
        #expect(rect.contains(a) && rect.contains(b))
        #expect(rect.width >= 400 * metre - 1)
        #expect(rect.height >= 400 * metre - 1)
        // At the rect's scale one cell is 56pt of its width: the members must be at least that far apart.
        let cellAtZoom = Double(GridClusterEngine.cellSize) * rect.width / Double(viewWidth)
        #expect(abs(b.y - a.y) >= cellAtZoom - 1e-6)
    }

    // MARK: Identity

    @Test func clusterIdIsTheSameForShuffledInputAndMembersAreSortedByStart() throws {
        let centre = cellCentre(city)
        let early = event(at: centre, minutes: 0)
        let middle = event(at: shifted(centre, screenPoints: 3, in: city), minutes: 30)
        let late = event(at: shifted(centre, screenPoints: 6, in: city), minutes: 60)
        let forward = try #require(clusters(engine.items(for: [late, early, middle], region: city, viewWidth: viewWidth)).first)
        let backward = try #require(clusters(engine.items(for: [middle, late, early], region: city, viewWidth: viewWidth)).first)
        #expect(forward.id == backward.id)
        #expect(forward.events.map(\.id) == [early.id, middle.id, late.id])
    }

    // MARK: Text

    @Test func titlesAndAccessibilityTextFollowTheVenues() {
        let sameVenue = ExploreCluster(
            events: [event(at: MKMapPoint(), venue: "Rogers Place"), event(at: MKMapPoint(), venue: "Rogers Place")],
            latitude: 0, longitude: 0, isStacked: true
        )
        #expect(sameVenue.title == "2 events at Rogers Place")
        #expect(sameVenue.accessibilityLabel() == "2 events at Rogers Place")
        #expect(sameVenue.accessibilityHint() == "Lists these events")

        let mixed = ExploreCluster(
            events: ["A", "B", "C"].map { event(at: MKMapPoint(), venue: $0) }, latitude: 0, longitude: 0, isStacked: false
        )
        #expect(mixed.title == "3 events here")
        #expect(mixed.accessibilityLabel() == "3 events")
        #expect(mixed.accessibilityHint() == "Zooms in")
    }

    // MARK: Zoom thresholds and edge cases (QA)

    @Test func aZeroOrNegativeWidthOrSpanLeavesEveryEventAPin() {
        let centre = cellCentre(city)
        let events = [event(at: centre), event(at: centre)]
        #expect(plainEvents(engine.items(for: events, region: city, viewWidth: -10)).count == 2)
        var flat = city
        flat.span.longitudeDelta = 0
        let items = engine.items(for: events, region: flat, viewWidth: viewWidth)
        #expect(plainEvents(items).count == 2)
        #expect(clusters(items).isEmpty)
    }

    @Test func zoomingInSeparatesAClusterOnceTheMembersAreMoreThanACellApart() {
        let centre = cellCentre(city)
        let a = event(at: shifted(centre, screenPoints: -15, in: city))
        let b = event(at: shifted(centre, screenPoints: 15, in: city))
        #expect(clusters(engine.items(for: [a, b], region: city, viewWidth: viewWidth)).count == 1)

        // 30pt apart at city zoom is 240pt apart after an 8x zoom, so no grid cell can hold both.
        var zoomed = city
        zoomed.span.latitudeDelta /= 8
        zoomed.span.longitudeDelta /= 8
        let items = engine.items(for: [a, b], region: zoomed, viewWidth: viewWidth)
        #expect(plainEvents(items).count == 2)
        #expect(clusters(items).isEmpty)
    }

    @Test func zoomingOutMergesPinsThatWereSeparate() {
        let centre = cellCentre(city)
        let a = event(at: centre)
        let b = event(at: shifted(centre, screenPoints: 120, in: city))
        #expect(clusters(engine.items(for: [a, b], region: city, viewWidth: viewWidth)).isEmpty)
        var wide = city
        wide.span.latitudeDelta *= 40
        wide.span.longitudeDelta *= 40
        #expect(clusters(engine.items(for: [a, b], region: wide, viewWidth: viewWidth)).count == 1)
    }

    @Test func aPairStraddlingACellEdgeStillMergesBecauseTheirPinsWouldOverlap() {
        // Changed from "stays separate": the grid edge no longer lets overlapping markers through.
        let edge = cellCentre(city)
        let cell = Double(GridClusterEngine.cellSize) * pointsPerScreenPoint(city)
        let boundary = MKMapPoint(x: edge.x + cell / 2, y: edge.y)
        let a = event(at: shifted(boundary, screenPoints: -1, in: city))
        let b = event(at: shifted(boundary, screenPoints: 1, in: city))
        let items = engine.items(for: [a, b], region: city, viewWidth: viewWidth)
        #expect(plainEvents(items).isEmpty)
        #expect(clusters(items).count == 1)
    }

    @Test func everyEventAppearsExactlyOnceAcrossPinsAndClusters() {
        let centre = cellCentre(city)
        let events = (0..<100).map { index in
            event(at: shifted(centre, screenPoints: Double(index % 10) * 9, Double(index / 10) * 31, in: city), minutes: index)
        }
        let items = engine.items(for: events, region: city, viewWidth: viewWidth)
        let ids = plainEvents(items).map(\.id) + clusters(items).flatMap { $0.events.map(\.id) }
        #expect(ids.count == 100)
        #expect(Set(ids) == Set(events.map(\.id)))
        #expect(clusters(items).allSatisfy { $0.count >= 2 })
    }

    @Test func aThreeMemberClusterSitsAtTheMeanMapPoint() throws {
        let centre = cellCentre(city)
        let points = [-6.0, 0, 6].map { shifted(centre, screenPoints: $0, in: city) }
        let items = engine.items(for: points.map { event(at: $0) }, region: city, viewWidth: viewWidth)
        let cluster = try #require(clusters(items).first)
        #expect(cluster.count == 3)
        #expect(abs(cluster.longitude - centre.coordinate.longitude) < 1e-6)
    }

    @Test func differentMemberSetsGiveDifferentIdsAndItemIdsArePrefixed() throws {
        let centre = cellCentre(city)
        let a = event(at: centre), b = event(at: shifted(centre, screenPoints: 3, in: city)), c = event(at: shifted(centre, screenPoints: 6, in: city))
        let two = try #require(clusters(engine.items(for: [a, b], region: city, viewWidth: viewWidth)).first)
        let three = try #require(clusters(engine.items(for: [a, b, c], region: city, viewWidth: viewWidth)).first)
        #expect(two.id != three.id)
        #expect(ExploreMapItem.cluster(two).id == "c-\(two.id)")
        #expect(ExploreMapItem.event(a).id == "e-\(a.id.uuidString)")
    }

    // MARK: Zoom rect

    @Test func theZoomRectForStackedMembersIsTheMinimumWidthCentredOnThem() throws {
        let point = cellCentre(city)
        let metre = MKMapPointsPerMeterAtLatitude(point.coordinate.latitude)
        let cluster = try #require(clusters(engine.items(for: [event(at: point), event(at: point)], region: city, viewWidth: viewWidth)).first)
        let rect = engine.zoomRect(for: cluster)
        #expect(abs(rect.width - 400 * metre) < 1e-3 * metre)
        #expect(abs(rect.height - 400 * metre) < 1e-3 * metre)
        #expect(abs(rect.midX - point.x) < 1e-3 * metre)
        #expect(abs(rect.midY - point.y) < 1e-3 * metre)
    }

    @Test func theZoomRectPadsLargeBoundsByHalfOnEachSide() throws {
        // Two members 1 km apart north-south: 1 km tall bounds, padded to 2 km; width stays at the 400 m minimum.
        let centre = cellCentre(city)
        let metre = MKMapPointsPerMeterAtLatitude(centre.coordinate.latitude)
        let a = MKMapPoint(x: centre.x, y: centre.y - 500 * metre)
        let b = MKMapPoint(x: centre.x, y: centre.y + 500 * metre)
        let cluster = ExploreCluster(
            events: [event(at: a), event(at: b)], latitude: centre.coordinate.latitude, longitude: centre.coordinate.longitude, isStacked: false
        )
        let rect = engine.zoomRect(for: cluster)
        #expect(abs(rect.height - 2000 * metre) < 1e-2 * metre)
        #expect(abs(rect.width - 400 * metre) < 1e-2 * metre)
        #expect(rect.contains(a) && rect.contains(b))
    }

    @Test func repeatedClusterTapsAlwaysEndInPinsOrStackedClustersNeverALoop() throws {
        // Members 2 km, 300 m and 0 m apart: tap every zoomable cluster until none remain.
        let centre = cellCentre(city)
        let metre = MKMapPointsPerMeterAtLatitude(centre.coordinate.latitude)
        func at(_ dx: Double, _ dy: Double) -> MKMapPoint { MKMapPoint(x: centre.x + dx * metre, y: centre.y + dy * metre) }
        let events = [at(0, 0), at(0, 0), at(300, 0), at(2000, 0), at(2000, 150)].map { event(at: $0) }

        var region = city
        var taps = 0
        while let zoomable = clusters(engine.items(for: events, region: region, viewWidth: viewWidth)).first(where: { !$0.isStacked }) {
            taps += 1
            #expect(taps <= 20, "cluster taps must converge")
            if taps > 20 { return }
            let before = region.span.longitudeDelta
            region = MKCoordinateRegion(engine.zoomRect(for: zoomable))
            #expect(region.span.longitudeDelta < before, "every tap zooms in")
            if region.span.longitudeDelta >= before { return }
        }
        #expect(taps >= 1)
    }

    // MARK: Text

    @Test func titlesCoverSingularAndLargeCounts() {
        let one = ExploreCluster(events: [event(at: MKMapPoint(), venue: "Rogers Place")], latitude: 0, longitude: 0, isStacked: true)
        #expect(one.title == "1 event at Rogers Place")
        let many = ExploreCluster(
            events: (0..<120).map { event(at: MKMapPoint(), venue: "V\($0)", minutes: $0) }, latitude: 0, longitude: 0, isStacked: false
        )
        #expect(many.title == "120 events here")
        #expect(many.accessibilityLabel() == "120 events")
        #expect(many.count == 120)
    }

    // MARK: Overlap

    /// Clustering runs on the main actor whenever the map's inputs change; the RPC returns up to 200
    /// events. The old merge pass rebuilt two footprints (with array allocations) for every pair it
    /// compared, which froze the map in Debug builds.
    @Test func clusteringTheLargestResultSetStaysFast() {
        var seed: UInt64 = 7
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let dense = (0..<200).map { _ in
            event(at: MKMapPoint(
                x: MKMapPoint(city.center).x + (next() - 0.5) * MKMapSize.world.width / 360 * 0.3,
                y: MKMapPoint(city.center).y + (next() - 0.5) * MKMapSize.world.width / 360 * 0.3
            ))
        }
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for span in [0.4, 0.2, 0.05, 0.01] {
                let region = MKCoordinateRegion(center: city.center, span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span))
                _ = engine.items(for: dense, region: region, viewWidth: viewWidth)
            }
        }
        #expect(elapsed < .milliseconds(250))
    }

    @Test func noTwoMarkersOverlapOnScreenForADenseSetAtAnyZoom() {
        var seed: UInt64 = 42
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let dense = (0..<100).map { _ in
            event(at: MKMapPoint(
                x: MKMapPoint(city.center).x + (next() - 0.5) * 0.15 * MKMapSize.world.width / 360 * 0.2 * 10,
                y: MKMapPoint(city.center).y + (next() - 0.5) * 0.15 * MKMapSize.world.width / 360 * 0.2 * 10
            ))
        }
        for span in [0.2, 0.05, 0.01, 0.002] {
            let region = MKCoordinateRegion(center: city.center, span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span))
            let scale = pointsPerScreenPoint(region)
            let rects: [CGRect] = engine.items(for: dense, region: region, viewWidth: viewWidth).map { item in
                let coordinate: CLLocationCoordinate2D
                let size: CGSize
                switch item {
                case .event(let event): coordinate = event.coordinate; size = GridClusterEngine.pinFootprint
                case .cluster(let cluster): coordinate = cluster.coordinate; size = GridClusterEngine.clusterFootprint
                }
                let point = MKMapPoint(coordinate)
                let isCluster = size == GridClusterEngine.clusterFootprint
                return CGRect(
                    x: point.x / scale - size.width / 2, y: point.y / scale - (isCluster ? size.height / 2 : size.height),
                    width: size.width, height: size.height
                )
            }
            for first in rects.indices {
                for second in rects.indices where second > first {
                    #expect(!rects[first].intersects(rects[second]), "span \(span): markers \(first) and \(second) overlap")
                }
            }
        }
    }

    @Test func labelledPinsMergeWhereBarePinsDoNot() {
        let scale = pointsPerScreenPoint(city)
        let origin = cellCentre(city)
        // 120 screen points apart: clear of each other as bare pins (48pt wide), overlapping as labelled ones (176pt).
        let first = event(at: origin)
        let second = event(at: MKMapPoint(x: origin.x + 120 * scale, y: origin.y))
        #expect(engine.items(for: [first, second], region: city, viewWidth: viewWidth).count == 2)
        let labelled = engine.items(for: [first, second], region: city, viewWidth: viewWidth, labelledPins: true)
        #expect(labelled.count == 1)
    }
}
