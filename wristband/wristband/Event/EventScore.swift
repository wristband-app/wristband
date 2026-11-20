//
//  EventScore.swift
//  wristband
//
//  Value type for the event_score RPC result (F3-01).
//  Decoded from [EventScoreRow] — the first row becomes the EventScore.
//  Pure data; no view logic; no Supabase SDK import.
//

import Foundation

// MARK: - EventScore

/// Aggregate score + histogram for an event across all wristbands (SECURITY DEFINER).
///
/// `avg == 0 && count == 0` is the zero-ratings state; `averageDisplay` returns "—".
/// `buckets` always has exactly 11 elements (scores 0–10 inclusive).
struct EventScore: Sendable {
    let avg: Double
    let count: Int
    /// Bucket counts for scores 0–10 inclusive. Length is always 11.
    let buckets: [Int]

    // MARK: - Helpers

    /// The highest bucket count. Guards against divide-by-zero in height calculations.
    var maxBucket: Int { buckets.max() ?? 0 }

    /// Index (0–10) of the tallest bar. Returns 0 when all buckets are zero.
    var tallestBucketIndex: Int {
        buckets.indices.max(by: { buckets[$0] < buckets[$1] }) ?? 0
    }

    /// Below this many ratings the server hides the average and histogram (privacy).
    static let minimumRatings = 3

    /// True when there are enough ratings to show the average and histogram.
    var isShown: Bool { count >= Self.minimumRatings }

    /// Formatted score string for display. Returns "—" until `isShown`.
    var averageDisplay: String {
        isShown ? String(format: "%.1f", avg) : "—"
    }

    /// "1 rating", "12 ratings", or "2 ratings · score at 3" while hidden.
    var countCaption: String {
        let noun = count == 1 ? "rating" : "ratings"
        return isShown || count == 0
            ? "\(count) \(noun)"
            : "\(count) \(noun) · score at \(Self.minimumRatings)"
    }
}

// MARK: - EventScoreRow (Decodable)

/// Intermediate type decoded from the event_score RPC JSON array.
///
/// PostgREST returns `numeric` as either a JSON number or a string depending on the
/// Supabase version; the custom decoder handles both.
struct EventScoreRow: Decodable {
    let avg: Double
    let count: Int
    let buckets: [Int]

    enum CodingKeys: String, CodingKey {
        case avg, count, buckets
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // PostgREST may return numeric as a JSON string to preserve precision.
        if let str = try? container.decode(String.self, forKey: .avg) {
            avg = Double(str) ?? 0
        } else {
            avg = (try? container.decode(Double.self, forKey: .avg)) ?? 0
        }
        count = try container.decode(Int.self, forKey: .count)
        buckets = try container.decode([Int].self, forKey: .buckets)
    }

    /// Converts this row into the value type used by the view model.
    var eventScore: EventScore {
        EventScore(avg: avg, count: count, buckets: buckets)
    }
}
