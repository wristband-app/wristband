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
}
