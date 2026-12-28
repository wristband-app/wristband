//
//  ExploreRepositoryDecodingTests.swift
//  wristbandTests
//
//  Decodes the `explore_events` RPC shape and checks the RPC params (issue #153).
//  No Supabase client, no network.
//

import Testing
import CoreLocation
import Foundation
@testable import wristband

@MainActor
@Suite("ExploreRepositoryDecoding")
struct ExploreRepositoryDecodingTests {

    private static let base = URL(string: "https://example.supabase.co")!
    private static let friendID = "11111111-1111-4111-8111-111111111111"
    private static let avatarPath = "11111111-1111-4111-8111-111111111111/1700000000000.jpg"

    // Three rows: everything set, everything optional null, and values this build doesn't know.
    private static let fixture = """
    [
      {
        "id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "name": "Night Fever", "category": "concert",
        "venue_name": "Rogers Place", "venue_city": "Edmonton", "lat": 53.5469, "lng": -113.4979,
        "starts_at": "2026-12-03T03:00:00.123+00:00", "doors_at": "2026-12-03T02:00:00+00:00",
        "ends_at": "2026-12-03T06:00:00+00:00", "price_min_cents": 7900, "price_currency": "CAD",
        "ticket_url": "https://example.com/tickets/night-fever",
        "image_url": "https://img.example/big.jpg", "thumb_url": "https://img.example/small.jpg",
        "artist_name": "Night Fever", "is_new": true,
        "friends_going": [{"id": "\(friendID)", "username": "mayac", "display_name": "Maya Chen", "avatar_url": "\(avatarPath)"}],
        "friends_going_count": 4, "friends_interested_count": 2, "distance_m": 1250.5,
        "my_status": "going", "saved": true
      },
      {
        "id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "name": "Afterglow", "category": "club",
        "venue_name": "Union Hall", "venue_city": null, "lat": 53.4995, "lng": -113.5135,
        "starts_at": "2026-12-04T05:00:00+00:00", "doors_at": null, "ends_at": null,
        "price_min_cents": null, "price_currency": null, "ticket_url": null,
        "image_url": null, "thumb_url": null, "artist_name": null, "is_new": false,
        "friends_going": [], "friends_going_count": 0, "friends_interested_count": 0,
        "distance_m": null, "my_status": null, "saved": false
      },
      {
        "id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc", "name": "Mystery", "category": "opera",
        "venue_name": "Somewhere", "venue_city": "Edmonton", "lat": 53.5, "lng": -113.5,
        "starts_at": "2026-12-05T05:00:00+00:00", "doors_at": null, "ends_at": null,
        "price_min_cents": null, "price_currency": null, "ticket_url": "http://insecure.example/t",
        "image_url": "http://insecure.example/i.jpg", "thumb_url": null, "artist_name": null, "is_new": false,
        "friends_going": [{"id": "\(friendID)", "username": null, "display_name": null, "avatar_url": "../../etc/passwd"}],
        "friends_going_count": 1, "friends_interested_count": 0,
        "distance_m": null, "my_status": "maybe", "saved": false
      }
    ]
    """

    private func decoded() throws -> [ExploreEvent] {
        try ExploreRPCDecoding.decode(Data(Self.fixture.utf8), avatarBase: Self.base)
    }

    private func row(_ index: Int) throws -> ExploreEvent {
        let events = try decoded()
        return try #require(events.indices.contains(index) ? events[index] : nil)
    }

    // MARK: - Photo credit

    /// One row with only the keys the test cares about; the rest of the shape is filled in.
    private func creditEvent(_ extra: String) throws -> ExploreEvent {
        let json = """
        [{"id": "dddddddd-dddd-4ddd-8ddd-dddddddddddd", "name": "Credit", "category": "concert",
          "venue_name": "Hall", "venue_city": null, "lat": 53.5, "lng": -113.5,
          "starts_at": "2026-12-05T05:00:00+00:00", "doors_at": null, "ends_at": null,
          "price_min_cents": null, "price_currency": null, "ticket_url": null, "thumb_url": null,
          "artist_name": null, "is_new": false, "friends_going": [], "friends_going_count": 0,
          "friends_interested_count": 0, "distance_m": null, "my_status": null, "saved": false\(extra)}]
        """
        return try #require(ExploreRPCDecoding.decode(Data(json.utf8), avatarBase: Self.base).first)
    }

    private static let commonsPage = "https://commons.wikimedia.org/wiki/File:Raph_PH.jpg"

    @Test func decodesPhotoCreditAndItsCommonsPage() throws {
        let event = try creditEvent(#", "image_url": "https://upload.wikimedia.org/a.jpg", "image_credit": "Raph_PH · CC BY 2.0", "image_credit_url": "\#(Self.commonsPage)""#)
        #expect(event.photoCredit == PhotoCredit(text: "Raph_PH · CC BY 2.0", pageURL: URL(string: Self.commonsPage)))
    }

    @Test func photoCreditIsNilWhenKeysAreMissingNullOrBlank() throws {
        #expect(try creditEvent(#", "image_url": "https://img.example/a.jpg""#).photoCredit == nil)
        #expect(try creditEvent(#", "image_url": "https://img.example/a.jpg", "image_credit": null, "image_credit_url": null"#).photoCredit == nil)
        #expect(try creditEvent(#", "image_url": "https://img.example/a.jpg", "image_credit": "  ""#).photoCredit == nil)
    }

    @Test func photoCreditIsNilWithoutAnImage() throws {
        #expect(try creditEvent(#", "image_url": null, "image_credit": "Raph_PH · CC BY 2.0""#).photoCredit == nil)
    }

    @Test func photoCreditPageMustBeHTTPSCommons() throws {
        for page in ["http://commons.wikimedia.org/wiki/File:A.jpg", "https://evil.example/wiki/File:A.jpg", "null"] {
            let value = page == "null" ? page : "\"\(page)\""
            let credit = try #require(try creditEvent(#", "image_url": "https://upload.wikimedia.org/a.jpg", "image_credit": "A · CC0", "image_credit_url": \#(value)"#).photoCredit)
            #expect(credit.text == "A · CC0")
            #expect(credit.pageURL == nil)
        }
    }

    // MARK: - Decoding

    @Test func decodesEveryField() throws {
        let events = try decoded()
        #expect(events.count == 3)
        let full = try #require(events.first)
        #expect(full.id == UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA"))
        #expect(full.name == "Night Fever")
        #expect(full.category == .concert)
        #expect(full.venueName == "Rogers Place")
        #expect(full.venueCity == "Edmonton")
        #expect(full.latitude == 53.5469)
        #expect(full.longitude == -113.4979)
        #expect(full.priceMinCents == 7900)
        #expect(full.priceCurrency == "CAD")
        #expect(full.ticketURL?.absoluteString == "https://example.com/tickets/night-fever")
        #expect(full.imageURL?.absoluteString == "https://img.example/big.jpg")
        #expect(full.thumbURL?.absoluteString == "https://img.example/small.jpg")
        #expect(full.artistName == "Night Fever")
        #expect(full.isNew)
        #expect(full.friendsGoingCount == 4)
        #expect(full.friendsInterestedCount == 2)
        #expect(full.distanceMeters == 1250.5)
        #expect(full.myStatus == .going)
        #expect(full.isSaved)
    }

    @Test func decodesTimestampsWithAndWithoutFractionalSeconds() throws {
        let events = try decoded()
        let start = try #require(events.first?.startsAt)
        #expect(abs(start.timeIntervalSince1970 - 1_796_266_800.123) < 0.001) // 2026-12-03T03:00:00.123Z
        let doors = try #require(events.first?.doorsAt)
        #expect(doors.timeIntervalSince1970 == 1_796_263_200) // 2026-12-03T02:00:00Z
        let end = try #require(events.first?.endsAt)
        #expect(end.timeIntervalSince1970 == 1_796_277_600) // 2026-12-03T06:00:00Z
    }

    @Test func nullableFieldsDecodeToNil() throws {
        let sparse = try row(1)
        #expect(sparse.category == .club)
        #expect(sparse.venueCity == nil)
        #expect(sparse.doorsAt == nil)
        #expect(sparse.endsAt == nil)
        #expect(sparse.priceMinCents == nil)
        #expect(sparse.priceCurrency == nil)
        #expect(sparse.priceLabel == nil)
        #expect(sparse.ticketURL == nil)
        #expect(sparse.imageURL == nil)
        #expect(sparse.thumbURL == nil)
        #expect(sparse.pinImageURL == nil)
        #expect(sparse.artistName == nil)
        #expect(sparse.friendsGoing.isEmpty)
        #expect(sparse.distanceMeters == nil)
        #expect(sparse.myStatus == nil)
        #expect(!sparse.isSaved)
    }

    @Test func friendsGoingResolveAvatarPaths() throws {
        let friend = try #require(try row(0).friendsGoing.first)
        #expect(friend.id == UUID(uuidString: Self.friendID))
        #expect(friend.username == "mayac")
        #expect(friend.displayName == "Maya Chen")
        #expect(friend.avatarURL == AvatarStorage.publicURL(path: Self.avatarPath, base: Self.base))
        #expect(friend.avatarURL != nil)
    }

    @Test func unknownCategoryAndStatusDoNotFailTheArray() throws {
        let odd = try row(2)
        #expect(odd.category == .concert)
        #expect(odd.myStatus == nil)
    }

    @Test func keepsOnlyHTTPSURLsAndValidAvatarPaths() throws {
        let odd = try row(2)
        #expect(odd.ticketURL == nil)
        #expect(odd.imageURL == nil)
        #expect(odd.friendsGoing.first?.avatarURL == nil)
    }

    @Test func malformedJSONThrows() {
        #expect(throws: (any Error).self) {
            try ExploreRPCDecoding.decode(Data("{}".utf8), avatarBase: Self.base)
        }
    }

    // MARK: - Params

    private func encode(_ query: ExploreQuery) throws -> [String: Any] {
        let data = try JSONEncoder().encode(ExploreRPCParams(query))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private let box = ExploreQuery(minLongitude: -113.7, minLatitude: 53.4, maxLongitude: -113.3, maxLatitude: 53.7)

    @Test func paramsUseTheSQLArgumentNames() throws {
        var query = box
        query.categories = [.festival, .club]
        query.from = Date(timeIntervalSince1970: 1_796_263_200)
        query.to = Date(timeIntervalSince1970: 1_796_277_600)
        query.sort = .closest
        query.userLatitude = 53.5
        query.userLongitude = -113.5
        query.limit = 50
        let json = try encode(query)
        #expect(Set(json.keys) == ["min_lng", "min_lat", "max_lng", "max_lat", "categories", "from_ts", "to_ts",
                                   "sort", "user_lng", "user_lat", "lim"])
        #expect(json["min_lng"] as? Double == -113.7)
        #expect(json["max_lat"] as? Double == 53.7)
        #expect(json["categories"] as? [String] == ["club", "festival"])
        #expect(json["from_ts"] as? String == "2026-12-03T02:00:00Z")
        #expect(json["to_ts"] as? String == "2026-12-03T06:00:00Z")
        #expect(json["sort"] as? String == "closest")
        #expect(json["user_lng"] as? Double == -113.5)
        #expect(json["user_lat"] as? Double == 53.5)
        #expect(json["lim"] as? Int == 50)
    }

    @Test func paramsSendFreeOnlyOnlyWhenOn() throws {
        #expect(try encode(box)["free_only"] == nil)
        var query = box
        query.freeOnly = true
        #expect(try encode(query)["free_only"] as? Bool == true)
    }

    @Test func paramsOmitEmptyCategoriesTextDatesAndMissingUserPoint() throws {
        let json = try encode(box)
        #expect(Set(json.keys) == ["min_lng", "min_lat", "max_lng", "max_lat", "sort", "lim"])
        #expect(json["sort"] as? String == "soonest")
        #expect(json["lim"] as? Int == 100)
    }

    @Test func paramsOmitAHalfUserPoint() throws {
        var query = box
        query.userLatitude = 53.5
        let json = try encode(query)
        #expect(json["user_lat"] == nil)
        #expect(json["user_lng"] == nil)
    }

    @Test func noTextIsSent() throws {
        #expect(try encode(box)["q"] == nil)
    }

    // MARK: - Search params

    private func encode(_ query: ExploreSearchQuery) throws -> [String: Any] {
        let data = try JSONEncoder().encode(ExploreSearchRPCParams(query))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func searchParamsUseTheSQLArgumentNames() throws {
        var filters = ExploreFilters()
        filters.categories = [.festival, .club]
        let window = (from: Date(timeIntervalSince1970: 1_796_263_200), to: Date(timeIntervalSince1970: 1_796_277_600))
        let query = ExploreSearchQuery(
            text: "  night ", filters: filters, window: window,
            near: CLLocationCoordinate2D(latitude: 53.5, longitude: -113.5)
        )
        let json = try encode(query)
        #expect(Set(json.keys) == ["q", "categories", "from_ts", "to_ts", "near_lng", "near_lat", "lim"])
        #expect(json["q"] as? String == "night")
        #expect(json["categories"] as? [String] == ["club", "festival"])
        #expect(json["from_ts"] as? String == "2026-12-03T02:00:00Z")
        #expect(json["to_ts"] as? String == "2026-12-03T06:00:00Z")
        #expect(json["near_lng"] as? Double == -113.5)
        #expect(json["near_lat"] as? Double == 53.5)
        #expect(json["lim"] as? Int == 5)
    }

    @Test func searchParamsOmitEmptyCategoriesDatesAndMissingPoint() throws {
        let json = try encode(ExploreSearchQuery(text: "ni", filters: ExploreFilters(), window: nil, near: nil))
        #expect(Set(json.keys) == ["q", "lim"])
    }

    // MARK: - Repository

    @Test func repositoryWithoutAClientThrowsNotConfigured() async {
        let repository = SupabaseExploreRepository(client: nil)
        await #expect(throws: ExploreRepositoryError.notConfigured) { try await repository.events(box) }
        await #expect(throws: ExploreRepositoryError.notConfigured) {
            try await repository.search(ExploreSearchQuery(text: "ni", filters: ExploreFilters(), window: nil, near: nil))
        }
        await #expect(throws: ExploreRepositoryError.notConfigured) {
            try await repository.setRSVP(eventID: UUID(), status: .going)
        }
        await #expect(throws: ExploreRepositoryError.notConfigured) {
            try await repository.friendsGoing(eventID: UUID())
        }
    }

    // MARK: - Friends going

    @Test func friendsDecodeInOrderWithAvatarsAndSkipRowsWithoutAUsername() throws {
        let json = """
        [
          {"created_at": "2026-12-02T10:00:00+00:00", "profiles": {"id": "\(Self.friendID)", "username": "mayac", "display_name": "Maya Chen", "avatar_url": "\(Self.avatarPath)", "city": "Edmonton"}},
          {"created_at": "2026-12-02T09:00:00+00:00", "profiles": {"id": "22222222-2222-4222-8222-222222222222", "username": null, "display_name": "No Name", "avatar_url": null, "city": null}},
          {"created_at": "2026-12-02T08:00:00+00:00", "profiles": {"id": "33333333-3333-4333-8333-333333333333", "username": "dev", "display_name": null, "avatar_url": "../x", "city": null}}
        ]
        """
        let people = try ExploreFriendsDecoding.decode(Data(json.utf8), avatarBase: Self.base)
        #expect(people.map(\.username) == ["mayac", "dev"])
        #expect(people.first?.displayName == "Maya Chen")
        #expect(people.first?.city == "Edmonton")
        #expect(people.first?.avatarURL?.absoluteString.hasSuffix(Self.avatarPath) == true)
        #expect(people.last?.avatarURL == nil)
    }

    @Test("the location sent is rounded to about 1 km")
    func locationIsCoarse() {
        #expect(coarseDegrees(53.546124) == 53.55)
        #expect(coarseDegrees(-113.493823) == -113.49)
        let params = SuggestedArtistsRPCParams(limit: 5, nearLatitude: 53.546124, nearLongitude: -113.493823)
        #expect(params.near_lat == 53.55 && params.near_lng == -113.49)
    }
}
