//
//  SearchRepositoryDecodingTests.swift
//  wristbandTests
//
//  Decodes the search RPC shapes and checks the RPC params and `ShowDay` (F-SEARCH slice 1, issue #177).
//  No Supabase client, no network.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("SearchRepositoryDecoding")
struct SearchRepositoryDecodingTests {

    @Test func artistHeaderKeepsPhotoSizesAndCreditTogether() throws {
        let photo = try #require(try SearchRPCDecoding.decodeArtistPhoto(Self.data(#"""
        {"image_url":"https://upload.wikimedia.org/full.jpg","thumb_url":"https://upload.wikimedia.org/small.jpg",
         "image_credit":"  Alex · CC BY 4.0  ","image_credit_url":"https://commons.wikimedia.org/wiki/File:Alex.jpg"}
        """#)))
        #expect(photo.url.lastPathComponent == "full.jpg")
        #expect(photo.alternate?.lastPathComponent == "small.jpg")
        #expect(photo.credit?.text == "Alex · CC BY 4.0")
        #expect(photo.credit?.pageURL?.host() == "commons.wikimedia.org")
    }

    @Test func artistHeaderRejectsMissingAndUncreditedImages() throws {
        for json in ["{}", #"{"image_url":"http://img.example/photo"}"#,
                     #"{"image_url":"https://upload.wikimedia.org/full.jpg","image_credit":" "}"#] {
            #expect(try SearchRPCDecoding.decodeArtistPhoto(Self.data(json)) == nil)
        }
    }

    @Test func artistHeaderUsesThumbnailAndRejectsForeignCreditLink() throws {
        let photo = try #require(try SearchRPCDecoding.decodeArtistPhoto(Self.data(#"""
        {"thumb_url":"https://img.example/small.jpg","image_credit":"Alex","image_credit_url":"https://example.org/file"}
        """#)))
        #expect(photo.url.lastPathComponent == "small.jpg")
        #expect(photo.alternate == nil)
        #expect(photo.credit?.text == "Alex")
        #expect(photo.credit?.pageURL == nil)
    }

    private static let base = URL(string: "https://example.supabase.co")!
    private static let artistID = "dc000000-0000-4000-8000-000000000001"
    private static let friendID = "11111111-1111-4111-8111-111111111111"

    private static func data(_ json: String) -> Data { Data(json.utf8) }

    private static func keys<T: Encodable>(_ value: T) throws -> Set<String> {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
        return Set(try #require(object as? [String: Any]).keys)
    }

    // MARK: search_suggest

    private static let hitsFixture = """
    [
      {"kind": "artist", "id": "\(artistID)", "title": "Daniel Caesar", "meta": "Artist · On tour", "artist_id": "\(artistID)",
       "image_url": "https://img.example/big.jpg", "thumb_url": "https://img.example/small.jpg",
       "starts_at": null, "day": null, "is_past": null, "venue_name": null, "city": null, "lat": null, "lng": null,
       "on_tour": true, "following": true, "my_score": null},
      {"kind": "show", "id": "dc100000-0000-4000-8000-000000000002", "title": "Daniel Caesar · Edmonton",
       "meta": "Rogers Place · Past show", "artist_id": "\(artistID)",
       "image_url": "http://img.example/insecure.jpg", "thumb_url": null,
       "starts_at": "2026-08-14T02:00:00+00:00", "day": "2026-08-13", "is_past": true,
       "venue_name": "Rogers Place", "city": "Edmonton", "lat": 53.5469, "lng": -113.4979,
       "on_tour": false, "following": false, "my_score": 9},
      {"kind": "venue", "id": null, "title": "Rogers Place", "meta": "Venue · Edmonton", "artist_id": null,
       "image_url": null, "thumb_url": null, "starts_at": null, "day": null, "is_past": null,
       "venue_name": "Rogers Place", "city": "Edmonton", "lat": 53.55, "lng": -113.5,
       "on_tour": false, "following": false, "my_score": null},
      {"kind": "playlist", "id": null, "title": "From a newer build"},
      {"kind": "show", "id": "dc100000-0000-4000-8000-000000000003", "title": "Bad day", "day": "not-a-date"}
    ]
    """

    @Test("search_suggest rows decode, ids are typed, unknown kinds and bad days are dropped")
    func decodesHits() throws {
        let hits = try SearchRPCDecoding.decodeHits(Self.data(Self.hitsFixture))
        try #require(hits.count == 3)
        #expect(hits[0].id == "artist:\(Self.artistID)")
        #expect(hits[0].imageURL == URL(string: "https://img.example/small.jpg"))   // thumb preferred
        #expect(hits[0].onTour && hits[0].isFollowing)
        #expect(hits[0].myScore == nil)
        #expect(hits[1].id == "show:dc100000-0000-4000-8000-000000000002")
        #expect(hits[1].imageURL == nil)                                              // http is dropped
        #expect(hits[1].day == ShowDay(isoDate: "2026-08-13"))
        #expect(hits[1].myScore == 9 && hits[1].isPast)
        #expect(hits[1].artistID == UUID(uuidString: Self.artistID))
        #expect(hits[2].id == "venue:rogers place|edmonton")
        #expect(hits[2].entityID == nil)
    }

    @Test("a malformed root throws")
    func malformedRootThrows() {
        #expect(throws: (any Error).self) { try SearchRPCDecoding.decodeHits(Self.data("{\"kind\": \"artist\"}")) }
    }

    // MARK: suggested_artists

    private static let suggestedFixture = """
    [
      {"artist_id": "\(artistID)", "name": "Dijon", "image_url": null, "thumb_url": "https://img.example/d.jpg",
       "reason": "friend_loves", "friend_id": "\(friendID)", "friend_name": "Maya Chen", "friend_username": "maya",
       "on_tour": false, "following": true},
      {"artist_id": "dc000000-0000-4000-8000-000000000002", "name": "Charlotte Day Wilson", "image_url": null, "thumb_url": null,
       "reason": "near_you", "friend_id": null, "friend_name": null, "friend_username": null, "on_tour": true, "following": false},
      {"artist_id": "dc000000-0000-4000-8000-000000000003", "name": "Daniel Caesar", "image_url": null, "thumb_url": null,
       "reason": "on_tour", "friend_id": null, "friend_name": null, "friend_username": null, "on_tour": true, "following": false},
      {"artist_id": "dc000000-0000-4000-8000-000000000004", "name": "Newer", "image_url": null, "thumb_url": null,
       "reason": "like_x", "friend_id": null, "friend_name": null, "friend_username": null, "on_tour": false, "following": false}
    ]
    """

    @Test("suggested_artists rows map reasons and drop unknown ones")
    func decodesSuggestedArtists() throws {
        let rows = try SearchRPCDecoding.decodeSuggestedArtists(Self.data(Self.suggestedFixture))
        try #require(rows.count == 3)
        #expect(rows[0].reason == .friendLoves(friend: FriendRef(id: UUID(uuidString: Self.friendID)!, displayName: "Maya Chen", username: "maya")))
        #expect(rows[0].artist.thumbURL == URL(string: "https://img.example/d.jpg"))
        #expect(rows[0].artist.isFollowing && !rows[0].artist.onTour)
        #expect(rows[1].reason == .nearYou && rows[1].artist.onTour)
        #expect(rows[2].reason == .onTour)
    }

    // MARK: artist_shows

    private static let showsFixture = """
    [
      {"event_id": "dc100000-0000-4000-8000-000000000002", "name": "Daniel Caesar", "venue_name": "Rogers Place",
       "city": "Edmonton", "region": "AB", "country": "CA", "starts_at": "2026-08-14T02:00:00.5+00:00", "day": "2026-08-13",
       "is_past": true, "lat": 53.5469, "lng": -113.4979, "distance_m": 1200.5, "my_score": 9,
       "my_wristband_id": "dc200000-0000-4000-8000-000000000001",
       "friends_there": [{"id": "\(friendID)", "username": "maya", "display_name": "Maya Chen", "avatar_url": "\(friendID)/1700000000000.jpg"},
                         {"id": "22222222-2222-4222-8222-222222222222", "username": "dev", "display_name": null, "avatar_url": null}],
       "friends_there_count": 3},
      {"event_id": "dc100000-0000-4000-8000-000000000003", "name": "Daniel Caesar", "venue_name": "Saddledome",
       "city": null, "region": null, "country": null, "starts_at": "2026-08-15T02:00:00+00:00", "day": "2026-08-14",
       "is_past": true, "lat": null, "lng": null, "distance_m": null, "my_score": null, "my_wristband_id": null,
       "friends_there": [], "friends_there_count": 0},
      {"event_id": "dc100000-0000-4000-8000-000000000004", "name": "Daniel Caesar", "venue_name": "Nowhere",
       "city": null, "region": null, "country": null, "starts_at": "2026-08-16T02:00:00+00:00", "day": "garbage",
       "is_past": true, "lat": null, "lng": null, "distance_m": null, "my_score": null, "my_wristband_id": null,
       "friends_there": [], "friends_there_count": 0}
    ]
    """

    @Test("artist_shows rows decode, with friends, optional fields and a dropped bad day")
    func decodesArtistShows() throws {
        let shows = try SearchRPCDecoding.decodeArtistShows(Self.data(Self.showsFixture), avatarBase: Self.base)
        try #require(shows.count == 2)
        let edmonton = shows[0]
        #expect(edmonton.day == ShowDay(isoDate: "2026-08-13"))
        #expect(edmonton.day.weekday == 5)                     // Thursday
        #expect(edmonton.myScore == 9 && edmonton.myWristbandID != nil)
        #expect(edmonton.friendsThere.count == 2 && edmonton.friendsThereCount == 3)
        #expect(edmonton.friendsThere[0].avatarURL == URL(string: "https://example.supabase.co/storage/v1/object/public/avatars/\(Self.friendID)/1700000000000.jpg"))
        #expect(edmonton.friendsThere[1].avatarURL == nil)
        #expect(edmonton.distanceMeters == 1200.5)
        // Fractional and non-fractional dates both parse.
        let whole = try #require(ISO8601DateFormatter().date(from: "2026-08-14T02:00:00Z"))
        #expect(edmonton.startsAt.timeIntervalSince(whole) == 0.5)
        #expect(shows[1].latitude == nil && shows[1].longitude == nil && shows[1].myScore == nil)
        #expect(shows[1].startsAt == whole.addingTimeInterval(86_400))
    }

    // MARK: params

    @Test("search_suggest params trim q, sort kinds, need a whole point and clamp lim")
    func suggestParams() throws {
        let params = SearchSuggestRPCParams(SearchSuggestQuery(
            text: "  dan ", limit: 99, kinds: [.venue, .artist], nearLatitude: 53.5, nearLongitude: nil))
        #expect(params.q == "dan")
        #expect(params.lim == 20)
        #expect(params.kinds == ["artist", "venue"])
        #expect(params.near_lat == nil && params.near_lng == nil)
        #expect(SearchSuggestRPCParams(SearchSuggestQuery(text: "x", limit: 0)).lim == 1)
        #expect(SearchSuggestRPCParams(SearchSuggestQuery(text: "x")).kinds == nil)
        #expect(try Self.keys(SearchSuggestRPCParams(SearchSuggestQuery(text: "x"))) == ["q", "lim"])
        let located = SearchSuggestRPCParams(SearchSuggestQuery(text: "x", nearLatitude: 53.5, nearLongitude: -113.5))
        #expect(located.near_lat == 53.5 && located.near_lng == -113.5)
    }

    @Test("artist_shows params use the SQL argument names and omit nil")
    func artistShowsParams() throws {
        let id = UUID()
        #expect(try Self.keys(ArtistShowsRPCParams(ArtistShowsQuery(artistID: id))) == ["artist", "period", "near", "sort"])
        let full = ArtistShowsRPCParams(ArtistShowsQuery(
            artistID: id, year: 2026, period: .past, nearMe: true, sort: .closest, nearLatitude: 53.5, nearLongitude: -113.5))
        #expect(try Self.keys(full) == ["artist", "show_year", "period", "near", "sort", "near_lng", "near_lat"])
        #expect(full.period == "past" && full.sort == "closest" && full.near)
    }

    @Test("follow_artist and suggested_artists params use the SQL argument names")
    func otherParams() throws {
        #expect(try Self.keys(FollowArtistRPCParams(artist: UUID(), follow: true)) == ["artist", "follow"])
        let params = SuggestedArtistsRPCParams(limit: 50, nearLatitude: nil, nearLongitude: -113.5)
        #expect(params.lim == 20 && params.near_lng == nil)
        #expect(try Self.keys(params) == ["lim"])
    }

    // MARK: ShowDay

    @Test("ShowDay parses valid dates and rejects bad ones")
    func showDay() throws {
        let day = try #require(ShowDay(isoDate: "2026-08-13"))
        #expect((day.year, day.month, day.day) == (2026, 8, 13))
        #expect(day.weekday == 5)
        for bad in ["2026-13-01", "", "2026-08", "2026-02-30", "26-08-13", "2026-8-3"] {
            #expect(ShowDay(isoDate: bad) == nil, "\(bad)")
        }
        #expect(try #require(ShowDay(isoDate: "2026-08-13")) < #require(ShowDay(isoDate: "2026-09-01")))
        #expect(try #require(ShowDay(isoDate: "2025-12-31")) < day)
    }

    // MARK: not configured

    @Test("without a client every call throws notConfigured")
    func notConfigured() async {
        let repository = SupabaseSearchRepository(client: nil)
        await #expect(throws: SearchRepositoryError.notConfigured) { try await repository.suggest(SearchSuggestQuery(text: "dan")) }
        await #expect(throws: SearchRepositoryError.notConfigured) {
            try await repository.suggestedArtists(limit: 5, nearLatitude: nil, nearLongitude: nil)
        }
        await #expect(throws: SearchRepositoryError.notConfigured) { try await repository.artistShows(ArtistShowsQuery(artistID: UUID())) }
        await #expect(throws: SearchRepositoryError.notConfigured) { try await repository.setFollowing(true, artistID: UUID()) }
    }
}
