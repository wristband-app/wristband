//
//  ArtistCityTests.swift
//  wristbandTests
//
//  Splitting "artist city" text, and grouping an artist's shows by how far they are.
//

import Foundation
import Testing
@testable import wristband

@Suite("ArtistCity")
struct ArtistCityTests {

    private let locale = Locale(identifier: "en_US")

    private func show(
        _ day: String, _ city: String?, country: String? = "CA", distance: Double? = nil, past: Bool = true
    ) throws -> ArtistShow {
        ArtistShow(id: UUID(), name: "A", venueName: "V", city: city, country: country, startsAt: .now,
                   day: try ShowDay.require(day), isPast: past, distanceMeters: distance)
    }

    @Test func candidateNamesLeaveAWordForTheCity() {
        #expect(ArtistCity.candidateNames(in: " Daniel  Caesar New York") == ["daniel", "daniel caesar", "daniel caesar new"])
        #expect(ArtistCity.candidateNames(in: "daniel") == [])
    }

    @Test(arguments: [
        ("Daniel Caesar edmonton", "Daniel Caesar", "edmonton"), ("beyonce new york", "Beyoncé", "new york"),
        ("daniel caesar", "Daniel Caesar", nil), ("danielle edmonton", "Daniel", nil),
    ] as [(String, String, String?)])
    func remainder(text: String, name: String, expected: String?) {
        #expect(ArtistCity.remainder(of: text, after: name) == expected)
    }

    @Test func showsInACityListUpcomingFirst() throws {
        let rows = [
            try show("2025-01-01", "Montréal"), try show("2026-01-01", "Montréal"), try show("2027-06-01", "Montréal", past: false),
            try show("2027-03-01", "Montréal", past: false), try show("2026-05-01", "Toronto"), try show("2026-06-01", nil),
        ]
        #expect(ArtistCity.shows(rows, in: "montr").map { [$0.day.year, $0.day.month] } == [[2027, 3], [2027, 6], [2026, 1], [2025, 1]])
    }

    @Test func sectionsGoFromCloseToFar() throws {
        let rows = [
            try show("2026-01-01", "Paris", country: "FR", distance: 7_000_000), try show("2026-01-02", "Toronto", distance: 2_700_000),
            try show("2026-01-03", "Edmonton", distance: 1_000), try show("2026-01-04", "Nowhere", country: nil),
            try show("2026-01-05", "Calgary", distance: 300_000),
        ]
        let home = HomePlace(city: "Edmonton", countryCode: "CA")
        let sections = ArtistResults.sections(rows, home: home)
        #expect(sections.map { $0.area.title(home: home, locale: locale) }
            == ["Shows close to Edmonton", "Shows in Canada", "International shows", "More shows"])
        #expect(sections.map { $0.shows.compactMap(\.city) } == [["Edmonton", "Calgary"], ["Toronto"], ["Paris"], ["Nowhere"]])
        // Without a country nothing is claimed about home or abroad.
        #expect(ArtistResults.sections(rows, home: nil).map(\.area) == [.nearby, .other])
        #expect(ShowArea.nearby.title(home: nil) == "Shows close to you")
        #expect(ShowArea.country.title(home: HomePlace(countryCode: "US"), locale: locale) == "Shows in the United States")
    }

    @Test func billingNamesTheTourOrTheFestival() throws {
        var row = try show("2026-01-01", "Montréal")
        #expect(row.billing(artist: "Daniel Caesar") == "Daniel Caesar")
        row.tourName = "Son of Spergy Tour"
        #expect(row.billing(artist: "Daniel Caesar") == "Daniel Caesar - Son of Spergy Tour")
        var festival = ArtistShow(id: UUID(), name: "Osheaga", venueName: "V", startsAt: .now, day: row.day)
        festival.isFestival = true
        #expect(festival.billing(artist: "Daniel Caesar") == "Daniel Caesar at Osheaga")
    }
}
