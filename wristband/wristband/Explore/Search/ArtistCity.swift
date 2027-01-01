//
//  ArtistCity.swift
//  wristband
//
//  Typing an artist and then a city ("daniel caesar edmonton"). Pure: which artist names the text could
//  start with, what is left after the name, and the rows it gives.
//

import Foundation

enum ArtistCity {

    /// Longer names than this aren't followed by a city in practice, and it keeps the request small.
    private static let maximumNameWords = 8

    /// Every run of leading words that leaves at least one over, lowercased like `artists.name_key`.
    static func candidateNames(in text: String) -> [String] {
        let words = text.lowercased().split(whereSeparator: \.isWhitespace)
        guard words.count > 1 else { return [] }
        return (1...min(words.count - 1, maximumNameWords)).map { words.prefix($0).joined(separator: " ") }
    }

    /// "edmonton" from "Daniel Caesar Edmonton". Nil when the text doesn't start with the whole name.
    static func remainder(of text: String, after name: String) -> String? {
        let words = fold(text).split(separator: " ")
        let nameWords = fold(name).split(separator: " ")
        guard words.count > nameWords.count, words.starts(with: nameWords) else { return nil }
        return words.dropFirst(nameWords.count).joined(separator: " ")
    }

    static func isPrefix(_ text: String, of name: String) -> Bool { fold(name).hasPrefix(fold(text)) }

    /// The shows whose city starts with the text: what's coming up first, then the most recent.
    static func shows(_ shows: [ArtistShow], in city: String) -> [ArtistShow] {
        let matches = ArtistResults.deduplicated(shows).filter { $0.city.map { isPrefix(city, of: $0) } ?? false }
        return matches.filter { !$0.isPast }.sorted { $0.day < $1.day } + matches.filter(\.isPast).sorted { $0.day > $1.day }
    }

    static func hit(for artist: ArtistRef) -> SearchHit {
        SearchHit(
            id: "artist:\(artist.id.uuidString.lowercased())", kind: .artist, entityID: artist.id, title: artist.name, meta: "Artist",
            artistID: artist.id, imageURL: artist.thumbURL ?? artist.imageURL, onTour: artist.onTour, isFollowing: artist.isFollowing
        )
    }

    /// "Edmonton", then "Aug 13, 2026 · Rogers Place".
    static func hit(for show: ArtistShow, artist: ArtistRef) -> SearchHit {
        SearchHit(
            id: "show:\(show.id.uuidString.lowercased())", kind: .show, entityID: show.id, title: "\(artist.name) · \(show.title)",
            meta: "\(show.day.shortText()), \(String(show.day.year)) · \(show.venueName)",
            artistID: artist.id, startsAt: show.startsAt, day: show.day,
            isPast: show.isPast, venueName: show.venueName, city: show.city, latitude: show.latitude, longitude: show.longitude,
            isFollowing: artist.isFollowing, myScore: show.myScore, isUnderArtist: true
        )
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
