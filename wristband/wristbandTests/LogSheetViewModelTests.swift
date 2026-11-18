//
//  LogSheetViewModelTests.swift
//  wristbandTests
//
//  Swift Testing suite for F4-01 LogSheetViewModel acceptance criteria.
//  Spec: .pipeline/f4-log-sheet/spec.md — Testing strategy, Unit tests section.
//
//  Seams under test:
//    - LogSheetViewModel: default values, setScore clamping, adjustScore boundaries,
//                         ratingWord(for:) correctness, makeDraft(for:) copy-through.
//    - LogVisibility: raw values match wristbands.visibility CHECK constraint.
//

import Testing
import Foundation
import SwiftUI
@testable import wristband

// MARK: - Stubs

private let stubEvent = Event(
    id: UUID(uuidString: "DDDDDDDD-0000-0000-0000-000000000001")!,
    name: "Night Fever",
    venueName: "Rogers Place",
    venueCity: "Edmonton",
    startsAt: Date(timeIntervalSince1970: 0),
    year: 2026,
    source: "ticketmaster",
    sourceId: "test-1"
)

// MARK: - Suite

@MainActor
@Suite("LogSheetViewModel")
struct LogSheetViewModelTests {

    // MARK: - Default values

    @Test("defaults: score 9, note empty, visibility friends")
    func defaults() {
        let vm = LogSheetViewModel()
        #expect(vm.score == 9,                    "score should default to 9 (V4Log HTML initial state)")
        #expect(vm.note == "",                    "note should default to empty string")
        #expect(vm.visibility == .friends,        "visibility should default to .friends")
    }

    // MARK: - setScore clamping

    @Test("setScore clamps negative values to 0")
    func setScoreClampsBelowZero() {
        let vm = LogSheetViewModel()
        vm.setScore(-3)
        #expect(vm.score == 0, "setScore(-3) should clamp to 0")
    }

    @Test("setScore clamps values above 10 to 10")
    func setScoreClampsAboveTen() {
        let vm = LogSheetViewModel()
        vm.setScore(42)
        #expect(vm.score == 10, "setScore(42) should clamp to 10")
    }

    @Test("setScore(0) leaves score at 0 — zero is a valid rating")
    func setScoreZeroIsValid() {
        let vm = LogSheetViewModel()
        vm.setScore(0)
        #expect(vm.score == 0, "score 0 (Walked out) is a valid rating, not clamped to 1")
    }

    @Test("setScore(10) leaves score at 10")
    func setScoreTen() {
        let vm = LogSheetViewModel()
        vm.setScore(10)
        #expect(vm.score == 10)
    }

    // MARK: - adjustScore boundaries

    @Test("adjustScore(.increment) at score 10 is a no-op")
    func adjustIncrementAtMax() {
        let vm = LogSheetViewModel()
        vm.setScore(10)
        vm.adjustScore(.increment)
        #expect(vm.score == 10, "adjustScore(.increment) at 10 must not exceed the maximum")
    }

    @Test("adjustScore(.decrement) at score 0 is a no-op")
    func adjustDecrementAtMin() {
        let vm = LogSheetViewModel()
        vm.setScore(0)
        vm.adjustScore(.decrement)
        #expect(vm.score == 0, "adjustScore(.decrement) at 0 must not go below the minimum")
    }

    @Test("adjustScore(.increment) at score 5 becomes 6")
    func adjustIncrementMid() {
        let vm = LogSheetViewModel()
        vm.setScore(5)
        vm.adjustScore(.increment)
        #expect(vm.score == 6)
    }

    @Test("adjustScore(.decrement) at score 5 becomes 4")
    func adjustDecrementMid() {
        let vm = LogSheetViewModel()
        vm.setScore(5)
        vm.adjustScore(.decrement)
        #expect(vm.score == 4)
    }

    // MARK: - ratingWord(for:)

    @Test("ratingWord returns expected string for each score 0…10",
          arguments: [
              (0, "Walked out"),
              (1, "Rough night"),
              (2, "Not for me"),
              (3, "Forgettable"),
              (4, "It was fine"),
              (5, "Decent"),
              (6, "Good night"),
              (7, "Really good"),
              (8, "Great show"),
              (9, "Unreal"),
              (10, "All-time best"),
          ] as [(Int, String)])
    func ratingWordForValidScore(entry: (Int, String)) {
        let (score, expected) = entry
        #expect(
            LogSheetViewModel.ratingWord(for: score) == expected,
            "ratingWord(for: \(score)) should be \"\(expected)\""
        )
    }

    @Test("ratingWord returns empty string for out-of-range scores")
    func ratingWordOutOfRange() {
        #expect(LogSheetViewModel.ratingWord(for: -1) == "", "score -1 should return empty string")
        #expect(LogSheetViewModel.ratingWord(for: 11) == "", "score 11 should return empty string")
    }

    // MARK: - makeDraft(for:)

    @Test("makeDraft copies all four fields from the current state")
    func makeDraftCopiesFields() {
        let vm = LogSheetViewModel()
        vm.setScore(7)
        vm.note = "Great lighting and sound mix."
        vm.visibility = .everyone

        let draft = vm.makeDraft(for: stubEvent)
        #expect(draft.eventID    == stubEvent.id, "eventID must match event.id")
        #expect(draft.score      == 7,            "score must copy current vm.score")
        #expect(draft.note       == "Great lighting and sound mix.", "note must copy current vm.note")
        #expect(draft.visibility == .everyone,    "visibility must copy current vm.visibility")
    }

    @Test("makeDraft with default state produces score 9, empty note, friends visibility")
    func makeDraftDefaults() {
        let vm = LogSheetViewModel()
        let draft = vm.makeDraft(for: stubEvent)
        #expect(draft.score      == 9,        "default score is 9")
        #expect(draft.note       == "",       "default note is empty")
        #expect(draft.visibility == .friends, "default visibility is .friends")
    }

    // MARK: - LogVisibility raw values

    @Test("LogVisibility raw values match wristbands.visibility CHECK constraint")
    func logVisibilityRawValues() {
        #expect(LogVisibility.friends.rawValue  == "friends",  "must match DB CHECK constraint value")
        #expect(LogVisibility.everyone.rawValue == "everyone", "must match DB CHECK constraint value")
    }

    @Test("LogVisibility labels are user-readable strings")
    func logVisibilityLabels() {
        #expect(LogVisibility.friends.label  == "Friends")
        #expect(LogVisibility.everyone.label == "Everyone")
    }
}
