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

    @Test("name falls back display name, username, You")
    func nameFallback() {
        let id = UUID()
        #expect(ProfileHeader(userID: id, username: "jordan", displayName: " Jordan A ", city: nil).name == "Jordan A")
        #expect(ProfileHeader(userID: id, username: "jordan", displayName: "  ", city: nil).name == "jordan")
        #expect(ProfileHeader(userID: id, username: nil, displayName: nil, city: nil).name == "You")
    }

    @Test("handle line shows the city only when present")
    func handleLine() {
        let id = UUID()
        #expect(ProfileHeader(userID: id, username: "jordan", displayName: nil, city: "Edmonton").handleLine == "@jordan · Edmonton")
        #expect(ProfileHeader(userID: id, username: "jordan", displayName: nil, city: "").handleLine == "@jordan")
        #expect(ProfileHeader(userID: id, username: nil, displayName: "J", city: "Edmonton").handleLine == nil)
    }

    @Test("initial is the first grapheme, uppercased")
    func initial() {
        #expect(ProfileHeader(userID: UUID(), username: nil, displayName: "élise", city: nil).initial == "É")
    }
}
