//
//  AvatarStorageTests.swift
//  wristbandTests
//
//  F9-02b: avatar object paths and public URLs.
//

import Testing
import Foundation
import Supabase
@testable import wristband

@Suite("AvatarStorage")
struct AvatarStorageTests {

    private let userID = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456789")!
    private let base = URL(string: "https://example.supabase.co")!

    @Test("objectPath lowercases the uid and uses unix milliseconds")
    func objectPath() {
        let path = AvatarStorage.objectPath(userID: userID, now: Date(timeIntervalSince1970: 1_732_000_000.123))
        #expect(path == "abcdef01-2345-6789-abcd-ef0123456789/1732000000123.jpg")
    }

    @Test("isValidPath accepts the shape and rejects everything else")
    func validity() {
        #expect(AvatarStorage.isValidPath("abcdef01-2345-6789-abcd-ef0123456789/1732000000123.jpg"))
        #expect(!AvatarStorage.isValidPath("ABCDEF01-2345-6789-ABCD-EF0123456789/1732000000123.jpg"))
        #expect(!AvatarStorage.isValidPath("../abcdef01-2345-6789-abcd-ef0123456789/1.jpg"))
        #expect(!AvatarStorage.isValidPath("abcdef01-2345-6789-abcd-ef0123456789/1.png"))
        #expect(!AvatarStorage.isValidPath("https://evil.example/a.jpg"))
    }

    @Test("publicURL builds the public object URL, nil for nil or invalid")
    func publicURL() {
        let path = "abcdef01-2345-6789-abcd-ef0123456789/1.jpg"
        #expect(AvatarStorage.publicURL(path: path, base: base)?.absoluteString
                == "https://example.supabase.co/storage/v1/object/public/avatars/\(path)")
        #expect(AvatarStorage.publicURL(path: nil, base: base) == nil)
        #expect(AvatarStorage.publicURL(path: "https://evil.example/a.jpg", base: base) == nil)
    }

    @Test("a missing bucket is recognised by its error name only")
    func missingBucket() {
        #expect(AvatarStorage.isMissingBucket(StorageError(statusCode: "400", message: "x", error: "Bucket not found")))
        #expect(!AvatarStorage.isMissingBucket(StorageError(statusCode: "404", message: "x", error: "not_found")))
        #expect(!AvatarStorage.isMissingBucket(StorageError(statusCode: "500", message: "x")))
        #expect(!AvatarStorage.isMissingBucket(URLError(.notConnectedToInternet)))
    }
}
