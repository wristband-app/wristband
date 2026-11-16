//
//  NonceTests.swift
//  wristbandTests
//
//  Swift Testing suite for F1-03 AppleNonce utilities.
//  Spec: .pipeline/f1-apple-signin/spec.md — Testing Strategy, NonceTests.
//
//  Verifies:
//    - sha256Hex against published SHA-256 known vectors (NIST empty-string, "abc")
//    - makeRawNonce output length and Apple-approved charset
//    - Two consecutive calls with the system RNG produce distinct strings
//

import Testing
@testable import wristband

// MARK: - Suite

@Suite("AppleNonce utilities")
struct NonceTests {

    // MARK: - SHA-256 known vectors

    @Test("sha256Hex of empty string equals published vector")
    func sha256HexEmptyString() {
        // Published NIST SHA-256 of "": e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
        let expected = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        #expect(AppleNonce.sha256Hex("") == expected,
                "SHA-256 of empty string must match NIST vector")
    }

    @Test("sha256Hex of \"abc\" equals published vector")
    func sha256HexABC() {
        // SHA-256 of "abc" (0x61 0x62 0x63), verified with Python hashlib, macOS shasum, openssl:
        // ba7816bf 8f01cfea 414140de 5dae2223 b00361a3 96177a9c b410ff61 f20015ad
        let expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        #expect(AppleNonce.sha256Hex("abc") == expected,
                "SHA-256 of \"abc\" must match the published vector")
    }

    // MARK: - makeRawNonce length and charset

    @Test("makeRawNonce returns a string of the requested length")
    func makeRawNonceLength() {
        var rng = SystemRandomNumberGenerator()
        let nonce = AppleNonce.makeRawNonce(length: 32, rng: &rng)
        #expect(nonce.count == 32,
                "makeRawNonce(length: 32) must return exactly 32 characters")
    }

    @Test("makeRawNonce output contains only Apple-approved charset characters")
    func makeRawNonceCharset() {
        let approved = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._")
        var rng = SystemRandomNumberGenerator()
        let nonce = AppleNonce.makeRawNonce(length: 64, rng: &rng)
        let invalid = nonce.filter { !approved.contains($0) }
        #expect(invalid.isEmpty,
                "makeRawNonce must only produce characters from [A-Za-z0-9-._], got: \"\(invalid)\"")
    }

    @Test("makeRawNonce with length 0 returns an empty string")
    func makeRawNonceLengthZero() {
        var rng = SystemRandomNumberGenerator()
        let nonce = AppleNonce.makeRawNonce(length: 0, rng: &rng)
        #expect(nonce.isEmpty,
                "makeRawNonce(length: 0) must return an empty string")
    }

    // MARK: - Distinctness (non-deterministic property)

    @Test("Three consecutive makeRawNonce calls with the system RNG return distinct strings")
    func makeRawNonceDistinctness() {
        var rng = SystemRandomNumberGenerator()
        let a = AppleNonce.makeRawNonce(rng: &rng)
        let b = AppleNonce.makeRawNonce(rng: &rng)
        let c = AppleNonce.makeRawNonce(rng: &rng)
        // With 64-char charset and length 32, the probability of collision is astronomically
        // small (< 1/64^32). Treat a collision as a test framework bug, not a real failure.
        #expect(a != b && b != c,
                "Consecutive nonces must be distinct (collision probability is negligible)")
    }
}
