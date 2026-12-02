//
//  ExploreModelTests.swift
//  wristbandTests
//
//  Pure tests for the Explore value types (issue #153).
//

import Testing
import CoreLocation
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
}
