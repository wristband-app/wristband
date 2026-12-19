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

    @Test func failedArtworkUsesOnlyTheOtherSizeOfTheSamePhoto() throws {
        let thumb = URL(fileURLWithPath: "/small.jpg")
        let full = URL(fileURLWithPath: "/large.jpg")
        let show = event(cents: nil, currency: nil, thumb: thumb, image: full)
        let pin = try #require(show.pinImageURL)
        #expect(show.alternateImageURL(after: pin) == full)
        let poster = try #require(show.posterImageURL)
        #expect(show.alternateImageURL(after: poster) == thumb)
        #expect(show.photoURLs == [full])
        let smallOnly = event(cents: nil, currency: nil, thumb: thumb)
        #expect(smallOnly.photoURLs == [thumb])
        #expect(smallOnly.alternateImageURL(after: thumb) == nil)
        let duplicate = event(cents: nil, currency: nil, thumb: full, image: full)
        #expect(duplicate.alternateImageURL(after: full) == nil)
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

    // MARK: - Filters

    /// A fixed UTC-7 so the tests don't depend on the time-zone database (Alberta DST rules).
    private static let mountain = TimeZone(secondsFromGMT: -7 * 3600) ?? .gmt

    /// 2026-11-27 20:00 at UTC-7.
    private var friday8PM: Date { Date(timeIntervalSince1970: 1_795_834_800) }

    @Test func filterSelectionIgnoresSortAndTheKeyDoesNot() {
        let base = ExploreFilters()
        var sorted = base
        sorted.sort = .friends
        var club = base
        club.categories = [.club]
        var window = base
        window.dates = ExploreDateRange(day: ExploreDay(year: 2026, month: 12, day: 2))
        #expect(base.filterSelection == sorted.filterSelection)
        #expect(base.filterSelection != club.filterSelection)
        #expect(base.filterSelection != window.filterSelection)
        let box = ExploreBox(region: region(53.5, -113.5))
        #expect(ExploreFetchKey(box: box, filters: base) != ExploreFetchKey(box: box, filters: club))
        #expect(ExploreFetchKey(box: box, filters: base) != ExploreFetchKey(box: box, filters: window))
        #expect(ExploreFetchKey(box: box, filters: base) == ExploreFetchKey(box: box, filters: base))
    }

    @Test func filtersDefaultToAnyDateAndSoonest() {
        let filters = ExploreFilters()
        #expect(filters.dates == nil)
        #expect(filters.sort == .soonest)
        #expect(filters.categories.isEmpty)
    }

    @Test func typeFiltersAndTitles() {
        #expect(EventCategory.typeFilters == [.concert, .festival, .club])
        #expect(EventCategory.typeFilters.map(\.pluralTitle) == ["Concerts", "Festivals", "Club nights"])
        #expect(ExploreSort.allCases.map(\.title) == ["Soonest", "Closest", "Most friends"])
    }

    @Test func typeLabelListsTheChosenTypesInTheFixedOrder() {
        var filters = ExploreFilters()
        #expect(filters.typeLabel == "All")
        filters.categories = [.club, .concert]
        #expect(filters.typeLabel == "Concerts, Club nights")
        filters.categories = [.club, .festival, .concert]
        #expect(filters.typeLabel == "Concerts, Festivals, Club nights")
    }

    @Test func typeLabelShowsFree() {
        var filters = ExploreFilters()
        filters.freeOnly = true
        #expect(filters.typeLabel == "Free")
        filters.categories = [.club, .concert]
        #expect(filters.typeLabel == "Concerts, Club nights · Free")
    }

    // MARK: - Card text

    private let english = Locale(identifier: "en_US")
    /// A clock before the card fixture, so it reads as upcoming whatever the real date is.
    private var beforeTheShow: Date { friday8PM.addingTimeInterval(-86_400) }
    private var edmontonZone: TimeZone { Self.mountain }

    private func card(
        distance: Double? = nil, friends: [FriendRef] = [], count: Int = 0,
        cents: Int? = 7900, saved: Bool = false, status: RSVPStatus? = nil
    ) -> ExploreEvent {
        ExploreEvent(
            id: UUID(), name: "Night Fever", category: .concert, venueName: "Rogers Place",
            latitude: 53.5, longitude: -113.5, startsAt: friday8PM,
            priceMinCents: cents, priceCurrency: cents == nil ? nil : "CAD",
            friendsGoing: friends, friendsGoingCount: count, distanceMeters: distance,
            myStatus: status, isSaved: saved
        )
    }

    private func friend(_ displayName: String?, username: String? = nil) -> FriendRef {
        FriendRef(id: UUID(), displayName: displayName, username: username)
    }

    @Test func distanceTextUsesRoadUnitsAndIsNilWithoutDistance() {
        #expect(card(distance: 1200).distanceText(locale: Locale(identifier: "en_CA")) == "1.2 km")
        #expect(card().distanceText(locale: Locale(identifier: "en_CA")) == nil)
    }

    @Test func cardWhenTextJoinsCategoryDayAndTime() {
        #expect(card().cardWhenText(locale: english, timeZone: edmontonZone, now: beforeTheShow) == "Concert · Fri, Nov 27 · 8 PM")
    }

    @Test func suggestionSubtitleIsCityAndDay() {
        var withCity = card()
        withCity.venueCity = "Edmonton"
        #expect(withCity.suggestionSubtitle(locale: english, timeZone: edmontonZone, now: beforeTheShow) == "Edmonton · Fri, Nov 27")
        #expect(card().suggestionSubtitle(locale: english, timeZone: edmontonZone, now: beforeTheShow) == "Rogers Place · Fri, Nov 27")
    }

    @Test func searchQueryTrimsTheTextAndRoundsTheOriginToHundredths() {
        let filters = ExploreFilters()
        func query(_ latitude: Double, _ longitude: Double) -> ExploreSearchQuery {
            ExploreSearchQuery(
                text: "  fe ", filters: filters, window: nil,
                near: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            )
        }
        let first = query(53.5412, -113.4938)
        #expect(first.text == "fe")
        #expect(first.nearLatitude == 53.54)
        #expect(first.nearLongitude == -113.49)
        let sameCell = query(53.5449, -113.4902)
        #expect(first == sameCell)
        #expect(first.hashValue == sameCell.hashValue)
        #expect(first != query(53.5551, -113.4938))
    }

    @Test func isPastUsesTheEndOrFourHoursAfterTheStart() {
        let start = card().startsAt
        #expect(!card().isPast(now: start))
        #expect(!card().isPast(now: start.addingTimeInterval(4 * 3600 - 1)))
        #expect(card().isPast(now: start.addingTimeInterval(4 * 3600)))
        var withEnd = card()
        withEnd.endsAt = start.addingTimeInterval(8 * 3600)
        #expect(!withEnd.isPast(now: start.addingTimeInterval(5 * 3600)))
        #expect(withEnd.isPast(now: start.addingTimeInterval(8 * 3600)))
    }

    @Test func aPastShowCarriesItsYear() {
        var past = card()
        past.venueCity = "Edmonton"
        let later = past.startsAt.addingTimeInterval(86_400 * 30)
        #expect(past.suggestionSubtitle(locale: english, timeZone: edmontonZone, now: later) == "Past · Edmonton · Nov 27, 2026")
        #expect(past.cardWhenText(locale: english, timeZone: edmontonZone, now: later) == "Concert · Fri, Nov 27, 2026 · 8 PM")
        #expect(past.dateStatText(locale: english, timeZone: edmontonZone, now: later) == "NOV 27 2026")
        #expect(past.dateStatAccessibilityText(locale: english, timeZone: edmontonZone, now: later) == "Date, November 27, 2026")
    }

    @Test func aPastCardDoesNotSpeakItsPrice() {
        let later = card().startsAt.addingTimeInterval(86_400 * 30)
        let past = card(cents: 7900).cardAccessibilityLabel(locale: english, timeZone: edmontonZone, now: later)
        #expect(!past.contains("$"))
        #expect(past.contains("2026"))
        #expect(card(cents: 7900).cardAccessibilityLabel(locale: english, timeZone: edmontonZone, now: beforeTheShow).contains("$79"))
    }

    @Test func aPastShowWithoutPriceOrImageHasNoMadeUpPrice() {
        let past = card(cents: nil)
        #expect(past.priceLabel == nil)
        #expect(past.ticketsStatText == "—")
        #expect(past.imageURL == nil && past.pinImageURL == nil)
    }

    @Test func dateChipShowsMonthAndDay() {
        #expect(card().dateChipMonth(locale: english, timeZone: edmontonZone) == "NOV")
        #expect(card().dateChipDay(locale: english, timeZone: edmontonZone) == "27")
    }

    @Test func friendsGoingTextByCount() {
        #expect(card().friendsGoingText == nil)
        #expect(card(friends: [friend("Maya Chen")], count: 1).friendsGoingText == "Maya is going")
        #expect(card(friends: [friend("Maya Chen")], count: 2).friendsGoingText == "Maya + 1 friend going")
        #expect(card(friends: [friend("Maya Chen")], count: 3).friendsGoingText == "Maya + 2 friends going")
    }

    @Test func friendsGoingTextFallsBackToUsernameAndCounts() {
        #expect(card(friends: [friend(nil, username: "maya")], count: 1).friendsGoingText == "maya is going")
        #expect(card(count: 1).friendsGoingText == "1 friend going")
        #expect(card(count: 4).friendsGoingText == "4 friends going")
    }

    @Test func cardAccessibilityLabelReadsEverythingThatIsKnown() {
        let full = card(
            distance: 1200, friends: [friend("Maya Chen")], count: 3, saved: true, status: .interested
        ).cardAccessibilityLabel(locale: Locale(identifier: "en_CA"), timeZone: edmontonZone, now: beforeTheShow)
        #expect(full.hasPrefix("Night Fever, Rogers Place, 1.2 kilometres, Concert, Friday, November 27, 8 PM"))
        #expect(full.hasSuffix("Maya and 2 friends going, From $79"))
        let bare = card(cents: nil).cardAccessibilityLabel(locale: english, timeZone: edmontonZone, now: beforeTheShow)
        #expect(bare == "Night Fever, Rogers Place, Concert, Friday, November 27, 8 PM")
    }

    @Test func photoCreditCaptionAndSpokenLabel() {
        let credit = PhotoCredit(text: "Raph_PH · CC BY 2.0")
        #expect(credit.captionText == "Photo: Raph_PH · CC BY 2.0")
        #expect(credit.accessibilityLabel == "Photo by Raph_PH, CC BY 2.0")
    }

    @Test func locationAccessMapsEveryAuthorizationStatus() {
        #expect(ExploreLocationAccess(.authorizedWhenInUse) == .allowed)
        #expect(ExploreLocationAccess(.authorizedAlways) == .allowed)
        #expect(ExploreLocationAccess(.notDetermined) == .notDetermined)
        #expect(ExploreLocationAccess(.denied) == .denied)
        #expect(ExploreLocationAccess(.restricted) == .denied)
    }
}
