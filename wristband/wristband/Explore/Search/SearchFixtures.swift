//
//  SearchFixtures.swift
//  wristband
//
//  Daniel Caesar and his five August 2026 dates, with the same cities, venues, coordinates and dates as `supabase/seed.sql`
//  (event ids here are made up; the seed keys its rows by `seed-dc-01..05`)
//  (the seed has no users, so the score and friends exist only here). For previews and tests.
//

#if DEBUG
import Foundation

enum SearchFixtures {

    static let danielCaesarID = UUID(uuidString: "dc000000-0000-4000-8000-000000000001")!
    private static let maya = FriendRef(id: UUID(uuidString: "aa000000-0000-4000-8000-000000000001")!, displayName: "Maya Chen", username: "maya")
    private static let dev = FriendRef(id: UUID(uuidString: "aa000000-0000-4000-8000-000000000002")!, displayName: "Dev Patel", username: "dev")

    static let danielCaesar = ArtistRef(id: danielCaesarID, name: "Daniel Caesar", onTour: false, isFollowing: false)

    static let danielCaesarShows: [ArtistShow] = [
        show(1, "Toronto", "ON", "Scotiabank Arena", 43.6435, -79.3791, "2026-08-03", "2026-08-04T00:00:00Z"),
        show(2, "Edmonton", "AB", "Rogers Place", 53.5469, -113.4979, "2026-08-13", "2026-08-14T02:00:00Z",
             score: 9, friends: [maya, dev], friendCount: 2, distance: 1_200),
        show(3, "Calgary", "AB", "Scotiabank Saddledome", 51.0374, -114.0519, "2026-08-14", "2026-08-15T02:00:00Z", distance: 280_000),
        show(4, "Vancouver", "BC", "Rogers Arena", 49.2778, -123.1089, "2026-08-16", "2026-08-17T03:00:00Z",
             friends: [dev], friendCount: 1),
        show(5, "Vancouver", "BC", "Rogers Arena", 49.2778, -123.1089, "2026-08-17", "2026-08-18T03:00:00Z"),
    ]

    static let suggestedArtists: [SuggestedArtist] = [
        SuggestedArtist(artist: ArtistRef(id: danielCaesarID, name: "Daniel Caesar", onTour: true), reason: .onTour),
        SuggestedArtist(artist: ArtistRef(id: UUID(uuidString: "dc000000-0000-4000-8000-000000000002")!, name: "Dijon"),
                        reason: .friendLoves(friend: maya)),
        SuggestedArtist(artist: ArtistRef(id: UUID(uuidString: "dc000000-0000-4000-8000-000000000003")!, name: "Charlotte Day Wilson", onTour: true),
                        reason: .nearYou),
    ]

    /// Typeahead hits for "dan": the artist, then one of his shows.
    static let hits: [SearchHit] = [
        SearchHit(id: "artist:\(danielCaesarID.uuidString.lowercased())", kind: .artist, entityID: danielCaesarID,
                  title: "Daniel Caesar", meta: "Artist", artistID: danielCaesarID),
        SearchHit(id: "show:\(danielCaesarShows[1].id.uuidString.lowercased())", kind: .show, entityID: danielCaesarShows[1].id,
                  title: "Daniel Caesar · Edmonton", meta: "Rogers Place · Past show", artistID: danielCaesarID,
                  startsAt: danielCaesarShows[1].startsAt, day: danielCaesarShows[1].day, isPast: true,
                  venueName: "Rogers Place", city: "Edmonton", latitude: 53.5469, longitude: -113.4979, myScore: 9),
    ]

    private static func show(
        _ number: Int, _ city: String, _ region: String, _ venue: String, _ latitude: Double, _ longitude: Double,
        _ day: String, _ start: String, score: Int? = nil, friends: [FriendRef] = [], friendCount: Int = 0, distance: Double? = nil
    ) -> ArtistShow {
        ArtistShow(
            id: UUID(uuidString: "dc100000-0000-4000-8000-00000000000\(number)")!,
            name: "Daniel Caesar", venueName: venue, city: city, region: region,
            startsAt: ISO8601DateFormatter().date(from: start) ?? .distantPast,
            day: ShowDay(isoDate: day) ?? ShowDay(isoDate: "2026-08-01")!, isPast: true,
            latitude: latitude, longitude: longitude, distanceMeters: distance, myScore: score,
            myWristbandID: score == nil ? nil : UUID(uuidString: "dc200000-0000-4000-8000-000000000001"),
            friendsThere: friends, friendsThereCount: friendCount
        )
    }
}
#endif
