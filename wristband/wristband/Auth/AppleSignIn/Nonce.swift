//
//  Nonce.swift
//  wristband
//
//  Pure static utilities for Apple Sign In nonce generation and hashing.
//
//  F1-03: Apple sign-in wiring.
//
//  `AppleNonce` is an uninhabited enum used as a namespace (no instances possible).
//  Both functions are injectable via an RNG parameter, keeping them deterministically
//  testable without reaching out to the system RNG.
//

import CryptoKit
import Foundation

// MARK: - AppleNonce

/// Namespace for Apple Sign In nonce utilities.
///
/// - `makeRawNonce(length:rng:)` — generates a random string in the Apple-approved
///   charset `[A-Za-z0-9-._]`.
/// - `sha256Hex(_:)` — SHA-256 hash of a string, hex-encoded lowercase.
enum AppleNonce {

    // MARK: - Constants

    /// Characters that Apple's nonce accepts per its documentation.
    private static let charset: [Character] =
        Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._")

    // MARK: - Public API

    /// Generates a random nonce string of the requested length using the supplied RNG.
    ///
    /// - Parameters:
    ///   - length: Number of characters. Defaults to 32 (256 bits of entropy).
    ///   - rng: Any `RandomNumberGenerator`. Pass a seeded fake for deterministic tests.
    /// - Returns: A random string drawn from `[A-Za-z0-9-._]`.
    static func makeRawNonce(length: Int = 32, rng: inout some RandomNumberGenerator) -> String {
        var result = ""
        result.reserveCapacity(length)
        for _ in 0..<length {
            let index = Int.random(in: 0..<charset.count, using: &rng)
            result.append(charset[index])
        }
        return result
    }

    /// Returns the SHA-256 hash of `input` as a lowercase hex string.
    ///
    /// - Parameter input: The raw nonce string.
    /// - Returns: 64-character lowercase hex string.
    static func sha256Hex(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
