//
//  EventScoreDecodingTests.swift
//  wristbandTests
//
//  Unit tests for EventScoreRow Decodable (F3-01).
//  Verifies that PostgREST's `numeric` type decodes correctly whether
//  it arrives as a JSON string ("8.70") or a JSON number (8.7).
//  No network calls; no Supabase SDK import.
//

import Testing
import Foundation
@testable import wristband

@Suite("EventScore decoding")
struct EventScoreDecodingTests {

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()

    private func makeBucketsJSON(_ buckets: [Int]) -> String {
        "[" + buckets.map(String.init).joined(separator: ",") + "]"
    }

    // MARK: - avg as JSON number

    @Test("decodes avg when PostgREST returns a JSON number")
    func decodesAvgAsNumber() throws {
        let json = """
        [{"avg": 8.7, "count": 212, "buckets": [0,0,0,0,0,1,4,20,60,98,29]}]
        """
        let rows = try decoder.decode([EventScoreRow].self, from: Data(json.utf8))
        let row = try #require(rows.first)
        #expect(row.avg == 8.7)
        #expect(row.count == 212)
        #expect(row.buckets.count == 11)
    }

    // MARK: - avg as JSON string

    @Test("decodes avg when PostgREST returns a JSON string")
    func decodesAvgAsString() throws {
        let json = """
        [{"avg": "8.70", "count": 212, "buckets": [0,0,0,0,0,1,4,20,60,98,29]}]
        """
        let rows = try decoder.decode([EventScoreRow].self, from: Data(json.utf8))
        let row = try #require(rows.first)
        #expect(row.avg == 8.7)
        #expect(row.count == 212)
        #expect(row.buckets.count == 11)
    }

    // MARK: - Zero-ratings case

    @Test("zero count produces averageDisplay '—'")
    func zeroCountProducesDash() throws {
        let json = """
        [{"avg": "0.00", "count": 0, "buckets": [0,0,0,0,0,0,0,0,0,0,0]}]
        """
        let rows = try decoder.decode([EventScoreRow].self, from: Data(json.utf8))
        let score = try #require(rows.first).eventScore
        #expect(score.count == 0)
        #expect(score.averageDisplay == "—")
    }

    // MARK: - eventScore conversion

    @Test("eventScore carries all fields through correctly")
    func eventScoreConversion() throws {
        let json = """
        [{"avg": "7.50", "count": 10, "buckets": [0,0,0,0,0,0,2,3,3,2,0]}]
        """
        let rows = try decoder.decode([EventScoreRow].self, from: Data(json.utf8))
        let score = try #require(rows.first).eventScore
        #expect(score.avg == 7.5)
        #expect(score.count == 10)
        #expect(score.buckets == [0,0,0,0,0,0,2,3,3,2,0])
    }

    // MARK: - Histogram helpers

    @Test("maxBucket returns the highest bucket value")
    func maxBucket() {
        let score = EventScore(avg: 9.0, count: 5, buckets: [0,0,0,0,0,0,0,1,2,2,0])
        #expect(score.maxBucket == 2)
    }

    @Test("tallestBucketIndex returns the first index with the max value")
    func tallestBucketIndex() {
        // Bucket 8 and 9 both have count 2.
        // `max(by:)` only replaces when strictly greater, so the first maximum (index 8) wins.
        let score = EventScore(avg: 9.0, count: 5, buckets: [0,0,0,0,0,0,0,1,2,2,0])
        #expect(score.tallestBucketIndex == 8)
    }

    @Test("averageDisplay formats one decimal place")
    func averageDisplayFormatting() {
        let score = EventScore(avg: 8.666, count: 3, buckets: Array(repeating: 0, count: 11))
        #expect(score.averageDisplay == "8.7")
    }

    @Test("averageDisplay returns dash for zero count even when avg is nonzero")
    func averageDisplayDashForZeroCount() {
        let score = EventScore(avg: 5.0, count: 0, buckets: Array(repeating: 0, count: 11))
        #expect(score.averageDisplay == "—")
    }

    @Test("score stays hidden below 3 ratings and shows at 3")
    func scoreHiddenBelowMinimum() {
        let two = EventScore(avg: 0, count: 2, buckets: Array(repeating: 0, count: 11))
        #expect(!two.isShown)
        #expect(two.averageDisplay == "—")
        #expect(two.countCaption == "2 ratings · score at 3")
        #expect(EventScore(avg: 0, count: 1, buckets: Array(repeating: 0, count: 11)).countCaption == "1 rating · score at 3")

        let three = EventScore(avg: 8, count: 3, buckets: Array(repeating: 0, count: 11))
        #expect(three.isShown)
        #expect(three.averageDisplay == "8.0")
        #expect(three.countCaption == "3 ratings")
    }
}
