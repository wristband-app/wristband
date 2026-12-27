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

    @Test("defaults: unrated, note empty, visibility friends")
    func defaults() {
        let vm = LogSheetViewModel()
        #expect(vm.score == nil,                  "a new log starts unrated")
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

    @Test("clearScore returns the log to unrated")
    func clearScoreReturnsToUnrated() {
        let vm = LogSheetViewModel()
        vm.setScore(8)
        vm.clearScore()
        #expect(vm.score == nil)
    }

    @Test("the first VoiceOver adjustment on an unrated log starts at 9")
    func adjustFromUnratedStartsAtNine() {
        let vm = LogSheetViewModel()
        vm.adjustScore(.increment)
        #expect(vm.score == 9)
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

    @Test("makeDraft with default state produces an unrated log, empty note, friends visibility")
    func makeDraftDefaults() {
        let vm = LogSheetViewModel()
        let draft = vm.makeDraft(for: stubEvent)
        #expect(draft.score      == nil,      "default score is unrated")
        #expect(draft.note       == "",       "default note is empty")
        #expect(draft.visibility == .friends, "default visibility is .friends")
    }

    // MARK: - LogVisibility raw values

    @Test("LogVisibility raw values match wristbands.visibility CHECK constraint")
    func logVisibilityRawValues() {
        #expect(LogVisibility.friends.rawValue  == "friends",  "must match DB CHECK constraint value")
        #expect(LogVisibility.everyone.rawValue == "everyone", "must match DB CHECK constraint value")
        #expect(LogVisibility.onlyMe.rawValue   == "private",  "must match DB CHECK constraint value")
    }

    @Test("LogVisibility labels are user-readable strings")
    func logVisibilityLabels() {
        #expect(LogVisibility.friends.label  == "Friends")
        #expect(LogVisibility.everyone.label == "Everyone")
        #expect(LogVisibility.onlyMe.label   == "Only me")
    }

    // MARK: - init(prefill:)

    @Test("init(prefill:) seeds score, note, and visibility from the prefill")
    func initPrefillSeeds() {
        let prefill = LogDraftPrefill(score: 7, note: "Loved the encore.", visibility: .everyone, serial: 42)
        let vm = LogSheetViewModel(prefill: prefill)
        #expect(vm.score == 7,            "score must match prefill.score")
        #expect(vm.note == "Loved the encore.", "note must match prefill.note")
        #expect(vm.visibility == .everyone, "visibility must match prefill.visibility")
    }

    @Test("init(prefill:) clamps score via setScore — out-of-range prefill is safe")
    func initPrefillClampsScore() {
        let prefill = LogDraftPrefill(score: 15, note: "", visibility: .friends, serial: nil)
        let vm = LogSheetViewModel(prefill: prefill)
        #expect(vm.score == 10, "score must be clamped to 10")
    }

    @Test("init(prefill:) with score 0 sets score to 0 (Walked out is valid)")
    func initPrefillScoreZero() {
        let prefill = LogDraftPrefill(score: 0, note: "", visibility: .friends, serial: nil)
        let vm = LogSheetViewModel(prefill: prefill)
        #expect(vm.score == 0)
    }

    @Test("init(prefill:) serial is not stored on the view model (hero preview only)")
    func initPrefillSerialIsNotStoredOnVM() {
        // The serial is used only by LogSheetView for the hero preview.
        // LogSheetViewModel has no serial property — confirm it still builds and
        // that makeDraft does not include serial.
        let prefill = LogDraftPrefill(score: 8, note: "Nice", visibility: .friends, serial: 99)
        let vm = LogSheetViewModel(prefill: prefill)
        let draft = vm.makeDraft(for: stubEvent)
        // If this compiles and score/note/visibility are correct, serial is not leaking.
        #expect(draft.score == 8)
        #expect(draft.note == "Nice")
        #expect(draft.visibility == .friends)
    }
}
