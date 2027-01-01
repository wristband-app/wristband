//
//  ArtistResultsFilterTests.swift
//  wristbandTests
//
//  The pure filter, count, sort, copy and camera-geometry functions behind artist results.
//

import CoreLocation
import Foundation
import MapKit
import Testing
@testable import wristband

@Suite("ArtistResultsFilter")
struct ArtistResultsFilterTests {

    private let shows = SearchFixtures.danielCaesarShows
    private let locale = Locale(identifier: "en_US")

    private func show(_ day: String, past: Bool = true, distance: Double? = nil) throws -> ArtistShow {
        ArtistShow(
            id: UUID(), name: "A", venueName: "V", city: "C", startsAt: .now, day: try ShowDay.require(day), isPast: past,
            latitude: 1, longitude: 1, distanceMeters: distance
        )
    }

    private func days(_ rows: [ArtistShow]) -> [String] { rows.map { String(format: "%02d", $0.day.day) } }

    @Test func allYearsAllPeriodsReturnsEveryDateNewestFirst() {
        #expect(days(ArtistResults.apply(shows, ArtistShowFilter(year: nil))) == ["17", "16", "14", "13", "03"])
    }

    @Test func periodSplitsOnIsPast() throws {
        let mixed = [try show("2026-08-01"), try show("2026-09-01", past: false)]
        #expect(ArtistResults.apply(mixed, ArtistShowFilter(period: .upcoming)).count == 1)
        #expect(ArtistResults.apply(mixed, ArtistShowFilter(period: .past)).count == 1)
    }

    @Test(arguments: [(299_999.0, true), (300_000, true), (300_001, false)])
    func nearMeRadius(distance: Double, kept: Bool) throws {
        #expect(ArtistResults.scoped([try show("2026-08-01", distance: distance)], year: nil, nearMe: true).count == (kept ? 1 : 0))
    }

    @Test func nearMeDropsDatesWithoutADistance() throws {
        #expect(ArtistResults.scoped([try show("2026-08-01")], year: nil, nearMe: true).isEmpty)
    }

    @Test func yearFilterKeepsOnlyThatYear() throws {
        let rows = [try show("2025-08-01"), try show("2026-08-01")]
        #expect(ArtistResults.apply(rows, ArtistShowFilter(year: 2025)).map(\.day.year) == [2025])
    }

    @Test func filterCombinations() throws {
        let rows = [
            try show("2026-08-01", distance: 10), try show("2026-09-01", past: false, distance: 400_000),
            try show("2025-08-01", distance: 20), try show("2025-09-01", past: false),
        ]
        for year in [nil, 2026, 2025] as [Int?] {
            for period in ShowPeriod.allCases {
                for nearMe in [false, true] {
                    let expected = rows.filter { row in
                        (year == nil || row.day.year == year) && (!nearMe || (row.distanceMeters ?? .infinity) <= 300_000)
                            && (period == .all || (period == .past) == row.isPast)
                    }
                    let actual = ArtistResults.apply(rows, ArtistShowFilter(year: year, period: period, nearMe: nearMe))
                    #expect(Set(actual.map(\.id)) == Set(expected.map(\.id)))
                    let counts = ArtistResults.counts(rows, year: year, nearMe: nearMe)
                    #expect(counts.all == counts.upcoming + counts.past)
                }
            }
        }
    }

    @Test func countsIgnorePeriodButApplyYearAndNear() {
        let counts = ArtistResults.counts(shows, year: 2026, nearMe: true)
        #expect(counts.all == 2 && counts.past == 2 && counts.upcoming == 0)
    }

    @Test func sortOrders() {
        #expect(days(ArtistResults.apply(shows, ArtistShowFilter(sort: .oldest))) == ["03", "13", "14", "16", "17"])
        // Edmonton, Calgary, then the rest newest first.
        #expect(days(ArtistResults.apply(shows, ArtistShowFilter(sort: .closest))) == ["13", "14", "17", "16", "03"])
    }

    @Test func duplicateDaysCollapseToFirst() throws {
        let first = try show("2026-08-01"), second = try show("2026-08-01")
        #expect(ArtistResults.deduplicated([first, second]).map(\.id) == [first.id])
    }

    @Test(arguments: [
        ([2026, 2025], 2026, false, 2026), ([2027, 2026], 2026, false, nil), ([2025], 2026, false, nil),
        ([2025, 2024], 2026, true, 2025), ([], 2026, false, nil),
    ] as [([Int], Int, Bool, Int?)])
    func defaultYear(years: [Int], current: Int, truncated: Bool, expected: Int?) throws {
        #expect(ArtistResults.defaultYear(years: years, currentYear: current, isTruncated: truncated) == expected)
    }

    @Test func yearsAreDistinctDescendingAndAnchorNeedsADistance() throws {
        #expect(ArtistResults.years([try show("2025-01-01"), try show("2026-01-01"), try show("2026-02-01")]) == [2026, 2025])
        #expect(ArtistResults.hasAnchor(shows))
        #expect(!ArtistResults.hasAnchor([try show("2026-01-01")]))
    }

    // MARK: Copy

    @Test func friendsText() throws {
        #expect((try fixtureShow(0)).friendsText == nil)
        #expect((try fixtureShow(3)).friendsText == "Dev was there")
        #expect((try fixtureShow(1)).friendsText == "Maya + 1 friend were there")
        var many = (try fixtureShow(1))
        many.friendsThereCount = 4
        #expect(many.friendsText == "Maya + 3 friends were there")
        many.friendsThere = [FriendRef(id: UUID(), displayName: nil, username: "sam")]
        #expect(many.friendsText == "sam + 3 friends were there")
        many.friendsThere = []
        #expect(many.friendsText == "A friend + 3 friends were there")
    }

    @Test func pinLabelAndRowCopy() throws {
        #expect((try fixtureShow(1)).pinLabel(locale: locale) == "Aug 13 · You were there")
        #expect((try fixtureShow(0)).pinLabel(locale: locale) == "Aug 3")
        #expect((try fixtureShow(1)).meta(locale: locale) == "Rogers Place · Thu")
        #expect((try fixtureShow(1)).accessibilityLabel(artist: "Daniel Caesar", locale: locale)
            == "Edmonton, Daniel Caesar, Son of Spergy Tour, Rogers Place, Thursday, August 13, 2026, you rated 9, Maya + 1 friend were there")
        #expect((try fixtureShow(0)).accessibilityLabel(artist: "Daniel Caesar", locale: locale) == "Toronto, Daniel Caesar, Son of Spergy Tour, Scotiabank Arena, Monday, August 3, 2026")
    }

    @Test func titleFallsBackToVenue() throws {
        var noCity = (try fixtureShow(0))
        noCity.city = nil
        #expect(noCity.title == "Scotiabank Arena")
        #expect(noCity.meta(locale: locale) == "Mon")
    }

    @Test func pinEventNeedsCoordinatesAndUsesTheArtistPhoto() throws {
        let url = URL(string: "https://example.com/a.jpg")
        let artist = ArtistRef(id: SearchFixtures.danielCaesarID, name: "Daniel Caesar", imageURL: url)
        let pin = try #require((try fixtureShow(1)).pinEvent(artist: artist))
        #expect(pin.id == (try fixtureShow(1)).id && pin.name == "Daniel Caesar" && pin.pinImageURL == url)
        var noPlace = (try fixtureShow(1))
        noPlace.latitude = nil
        #expect(noPlace.pinEvent(artist: artist) == nil)
    }

    // MARK: Geometry

    private var coordinates: [CLLocationCoordinate2D] { shows.compactMap(\.coordinate) }

    @Test func fitRectEmptyIsNil() {
        #expect(ArtistResultsGeometry.fitRect(for: []) == nil)
    }

    @Test func fitRectSingleUsesMinimumSideCentred() throws {
        let centre = ExploreViewModel.edmontonCenter
        let rect = try #require(ArtistResultsGeometry.fitRect(for: [centre]))
        let minimum = ArtistResultsGeometry.minimumSideMeters * MKMapPointsPerMeterAtLatitude(centre.latitude)
        #expect(abs(rect.width - minimum) < 1 && abs(rect.height - minimum) < 1)
        #expect(abs(MKMapPoint(centre).x - rect.midX) < 1)
    }

    @Test func fitRectContainsAllWithPadding() throws {
        let rect = try #require(ArtistResultsGeometry.fitRect(for: coordinates))
        for coordinate in coordinates { #expect(rect.contains(MKMapPoint(coordinate))) }
        let bounds = coordinates.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 0, height: 0))) }
        #expect(rect.width > bounds.width)
    }

    @Test func outsideCounts() {
        #expect(ArtistResultsGeometry.outsideCount(coordinates, region: ExploreViewModel.edmontonRegion) == 4)
        let continent = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 50, longitude: -100), span: MKCoordinateSpan(latitudeDelta: 40, longitudeDelta: 80))
        #expect(ArtistResultsGeometry.outsideCount(coordinates, region: continent) == 0)
        #expect(ArtistResultsGeometry.outsideCount([], region: continent) == 0)
    }

    @Test func pinAccessibilityLabel() throws {
        let locale = Locale(identifier: "en_US")
        let artist = SearchFixtures.danielCaesar
        let edmonton = try #require(SearchFixtures.danielCaesarShows.first { $0.city == "Edmonton" })
        let toronto = try #require(SearchFixtures.danielCaesarShows.first { $0.city == "Toronto" })
        #expect(edmonton.pinAccessibilityLabel(artist: artist, locale: locale)
            == "Daniel Caesar, Rogers Place, Edmonton, Thursday, August 13, 2026, you were there")
        #expect(toronto.pinAccessibilityLabel(artist: artist, locale: locale)
            == "Daniel Caesar, Scotiabank Arena, Toronto, Monday, August 3, 2026")
    }
}
