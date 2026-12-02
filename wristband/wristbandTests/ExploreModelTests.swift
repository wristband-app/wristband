//
//  ExploreModelTests.swift
//  wristbandTests
//
//  Pure tests for the Explore value types (issue #153).
//

import Testing
import CoreLocation
import MapKit
import Foundation
@testable import wristband

@MainActor
@Suite("ExploreModel")
struct ExploreModelTests {

    private func event(cents: Int?, currency: String?, thumb: URL? = nil, image: URL? = nil) -> ExploreEvent {
        ExploreEvent(
            id: UUID(), name: "Night Fever", category: .concert, venueName: "Rogers Place",
            latitude: 53.5469, longitude: -113.4979, startsAt: Date(timeIntervalSince1970: 1_800_000_000),
            priceMinCents: cents, priceCurrency: currency, imageURL: image, thumbURL: thumb
        )
    }

    @Test func priceLabelIsNilWithoutAPrice() {
        #expect(event(cents: nil, currency: nil).priceLabel == nil)
    }

    @Test func priceLabelSaysFreeForZero() {
        #expect(event(cents: 0, currency: "CAD").priceLabel == "Free")
    }

    @Test func priceLabelDropsWholeCents() {
        #expect(event(cents: 7900, currency: "CAD").priceLabel == "From $79")
        #expect(event(cents: 7900, currency: "USD").priceLabel == "From $79")
    }

    @Test func priceLabelKeepsCentsWhenNotWhole() {
        #expect(event(cents: 4550, currency: "CAD").priceLabel == "From $45.50")
    }

    @Test func priceLabelGroupsThousands() {
        #expect(event(cents: 123_400, currency: "USD").priceLabel == "From $1,234")
    }

    @Test func pinImagePrefersTheThumbnail() throws {
        let thumb = try #require(URL(string: "https://img.example/small.jpg"))
        let image = try #require(URL(string: "https://img.example/big.jpg"))
        #expect(event(cents: nil, currency: nil, thumb: thumb, image: image).pinImageURL == thumb)
        #expect(event(cents: nil, currency: nil, image: image).pinImageURL == image)
        #expect(event(cents: nil, currency: nil).pinImageURL == nil)
    }

    @Test func photoURLsHoldTheImageOrNothing() throws {
        let image = try #require(URL(string: "https://img.example/big.jpg"))
        #expect(event(cents: nil, currency: nil, image: image).photoURLs == [image])
        #expect(event(cents: nil, currency: nil).photoURLs.isEmpty)
    }

    @Test func coordinateMirrorsTheStoredDoubles() {
        let coordinate = event(cents: nil, currency: nil).coordinate
        #expect(coordinate.latitude == 53.5469)
        #expect(coordinate.longitude == -113.4979)
    }

    @Test func categoryTitles() {
        #expect(EventCategory.allCases.map(\.title) == ["Concert", "Festival", "Club night", "Theatre", "Sports"])
    }

    // MARK: - Pin text (issue #154)

    private static let enUS = Locale(identifier: "en_US")
    private static let utc = TimeZone(identifier: "UTC") ?? .gmt

    private func event(at date: Date) -> ExploreEvent {
        ExploreEvent(
            id: UUID(), name: "Night Fever", category: .concert, venueName: "Rogers Place",
            latitude: 53.5469, longitude: -113.4979, startsAt: date
        )
    }

    /// 2026-11-27 20:00 UTC, a Friday.
    private let fridayEight = Date(timeIntervalSince1970: 1_795_809_600)

    @Test func pinTimeDropsMinutesOnTheHour() {
        #expect(event(at: fridayEight).pinTimeText(locale: Self.enUS, timeZone: Self.utc) == "8 PM")
    }

    @Test func pinTimeKeepsMinutes() {
        #expect(event(at: fridayEight.addingTimeInterval(30 * 60)).pinTimeText(locale: Self.enUS, timeZone: Self.utc) == "8:30 PM")
    }

    @Test func pinAccessibilityLabelReadsNameDayTimeVenue() {
        #expect(event(at: fridayEight).pinAccessibilityLabel(locale: Self.enUS, timeZone: Self.utc)
                == "Night Fever, Friday, November 27, 8 PM, Rogers Place")
    }

    // MARK: - ExploreBox

    private func region(_ latitude: Double, _ longitude: Double, span: Double = 0.1) -> MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
        )
    }

    @Test func boxRoundsOutwardToHundredths() {
        let box = ExploreBox(region: region(53.5004, -113.5004, span: 0.1))
        #expect(box.minLatitude == 53.45)
        #expect(box.maxLatitude == 53.56)
        #expect(box.minLongitude == -113.56)
        #expect(box.maxLongitude == -113.45)
    }

    @Test func nearbyRegionsShareABox() {
        #expect(ExploreBox(region: region(53.5001, -113.5001)) == ExploreBox(region: region(53.5002, -113.5002)))
        #expect(ExploreBox(region: region(53.5001, -113.5001)) != ExploreBox(region: region(53.7, -113.5)))
    }

    @Test func boxIsClampedToValidRanges() {
        let box = ExploreBox(region: region(89.99, 179.99, span: 1))
        #expect(box.maxLatitude == 90)
        #expect(box.maxLongitude == 180)
    }
}
