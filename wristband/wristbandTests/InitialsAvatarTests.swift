//
//  InitialsAvatarTests.swift
//  wristbandTests
//
//  F5-01: avatar palette stability and ProfileHeader fallbacks.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("InitialsAvatar and ProfileHeader")
struct InitialsAvatarTests {

    @Test("palette index is deterministic for a fixed UUID")
    func paletteIndexStable() {
        // Bytes 0x00...0x0F sum to 120; 120 % 4 == 0.
        let id = UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E0F")!
        #expect(InitialsAvatar.paletteIndex(for: id) == 0)
        // Last byte 1 more: sum 121; 121 % 4 == 1.
        let next = UUID(uuidString: "00010203-0405-0607-0809-0A0B0C0D0E10")!
        #expect(InitialsAvatar.paletteIndex(for: next) == 1)
    }

    @Test("palette index is always in range")
    func paletteIndexRange() {
        for _ in 0..<200 {
            #expect((0...3).contains(InitialsAvatar.paletteIndex(for: UUID())))
        }
    }

    @Test("initial is the first grapheme, uppercased")
    func initial() {
        #expect(ProfileHeader(userID: UUID(), username: nil, displayName: "élise", city: nil).initial == "É")
    }
}
