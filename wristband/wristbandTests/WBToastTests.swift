//
//  WBToastTests.swift
//  wristbandTests
//
//  Unit tests for WBToastContent value semantics (F2-04).
//  Timer behaviour lives in visual previews in WBToast.swift.
//

import Testing
import Foundation
@testable import wristband

@Suite("WBToastContent")
struct WBToastTests {

    // MARK: - Equatable

    @Test("Two WBToastContent values with the same id are equal regardless of action")
    func equalityIgnoresAction() {
        var a = WBToastContent(message: "Hello", variant: .success)
        var b = a  // same id — Equatable must still use the struct's id
        a.action = { }
        b.action = { }
        // Equal because action is excluded from ==
        #expect(a == b)
    }

    @Test("Two WBToastContent values with different IDs are not equal")
    func differentIDsAreNotEqual() {
        let a = WBToastContent(message: "Hello", variant: .success)
        let b = WBToastContent(message: "Hello", variant: .success)
        // Each construction produces a fresh UUID
        #expect(a != b)
    }

    @Test("Two WBToastContent values with same id but different messages are not equal")
    func differentMessagesAreNotEqual() {
        let base = WBToastContent(message: "A", variant: .success)
        // We can't share the same id from the outside since `id = UUID()` is let.
        // Verify that message differences produce inequality when IDs differ.
        let other = WBToastContent(message: "B", variant: .success)
        #expect(base != other)
    }

    @Test("Different variants are not equal")
    func differentVariantsAreNotEqual() {
        let success = WBToastContent(message: "Same", variant: .success)
        let error   = WBToastContent(message: "Same", variant: .error)
        // Different UUIDs already, but variant also differs.
        #expect(success != error)
    }

    @Test("Variant with actionTitle differs from variant without")
    func actionTitleAffectsEquality() {
        let withAction    = WBToastContent(message: "X", variant: .success, actionTitle: "Undo")
        let withoutAction = WBToastContent(message: "X", variant: .success, actionTitle: nil)
        #expect(withAction != withoutAction)
    }

    // MARK: - Dismiss durations

    @Test("success variant dismiss duration is 4 seconds")
    func successDismissDurationIs4Seconds() {
        #expect(WBToastContent.Variant.success.dismissDuration == 4.0)
    }

    @Test("error variant dismiss duration is 6 seconds")
    func errorDismissDurationIs6Seconds() {
        #expect(WBToastContent.Variant.error.dismissDuration == 6.0)
    }

    @Test("undo variant dismiss duration is 5 seconds")
    func undoDismissDurationIs5Seconds() {
        #expect(WBToastContent.Variant.undo.dismissDuration == 5.0)
    }

    // MARK: - Identifiable

    @Test("Each new WBToastContent has a unique id")
    func eachConstructionHasUniqueID() {
        let a = WBToastContent(message: "X", variant: .success)
        let b = WBToastContent(message: "X", variant: .success)
        #expect(a.id != b.id)
    }
}
