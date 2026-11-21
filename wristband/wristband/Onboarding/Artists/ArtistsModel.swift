//
//  ArtistsModel.swift
//  wristband
//
//  F9-03b: curated artist list, monogram rule and name filtering for the artists step.
//

import Foundation

enum ArtistCatalog {

    /// V4Artists names in design order. Replace with real artist data when F11 lands.
    static let featured = [
        "Night Fever", "Glass Coast", "Low Satellites", "Harbor Lights",
        "Big Quiet", "Cassette Hearts", "Moth & Wire", "Paper Lanterns",
        "Juniper Static", "Field Notes", "Afterglow", "Sundial Club",
    ]

    static let maximumNameLength = 100
    static let minimumQueryLength = 2

    /// First letter of each word, first two only (V4Artists rule): "Moth & Wire" gives "M&".
    static func monogram(for name: String) -> String {
        String(name.split(whereSeparator: \.isWhitespace).compactMap(\.first).prefix(2))
    }

    /// Drops names the table would reject (over 100 characters or control characters) and
    /// case-insensitive duplicates (first spelling wins), keeping order. `limit` caps the result.
    static func distinctValid(_ names: [String], limit: Int = .max) -> [String] {
        var seen = Set<String>()
        var kept: [String] = []
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  trimmed.count <= maximumNameLength,
                  !trimmed.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }),
                  seen.insert(trimmed.lowercased()).inserted
            else { continue }
            kept.append(trimmed)
            if kept.count == limit { break }
        }
        return kept
    }

    /// PostgREST treats these as filter syntax, so they are removed before `ilike`.
    static func sanitisedQuery(_ query: String) -> String {
        let reserved = Set("%_*\\,()")
        return String(query.filter { !reserved.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
