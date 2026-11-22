//
//  WristbandPhotoPathsTests.swift
//  wristbandTests
//

import Testing
import Foundation
@testable import wristband

@Suite("WristbandPhotoPaths")
struct WristbandPhotoPathsTests {

    @Test("path is lowercased with the index added to the millisecond stamp")
    func shape() {
        let owner = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let wristband = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
        let path = WristbandPhotoPaths.objectPath(ownerID: owner, wristbandID: wristband, now: Date(timeIntervalSince1970: 1), index: 2)
        #expect(path == "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb_1002.jpg")
        #expect(WristbandPhotoPaths.isValid(path))
    }

    @Test("rejects uppercase, nested, wrong extension and a missing underscore")
    func invalid() {
        let uid = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
        #expect(!WristbandPhotoPaths.isValid("\(uid.uppercased())/\(uid)_1.jpg"))
        #expect(!WristbandPhotoPaths.isValid("x/\(uid)/\(uid)_1.jpg"))
        #expect(!WristbandPhotoPaths.isValid("\(uid)/\(uid)_1.png"))
        #expect(!WristbandPhotoPaths.isValid("\(uid)/\(uid)1.jpg"))
    }
}
