//
//  UsernameValidationTests.swift
//  wristbandTests
//
//  Pure, synchronous tests for the normalise and syncValidate helpers (F1-04).
//  No async, no mocks — the helpers are free functions in the main target.
//
//  Spec: .pipeline/f1-username/spec.md § Testing Strategy
//

import Testing
@testable import wristband

@Suite("Username validation — normalise")
struct NormaliseTests {

    @Test("lowercases the input")
    func lowercasesInput() {
        #expect(normalise("JORDAN") == "jordan")
    }

    @Test("drops spaces and uppercase")
    func dropsSpacesAndUppercase() {
        #expect(normalise("Jordan A.") == "jordana.")
    }

    @Test("drops emoji and non-ASCII")
    func dropsEmoji() {
        #expect(normalise("abc\u{1F3B5}def") == "abcdef")
    }

    @Test("strips disallowed punctuation")
    func stripsDisallowedPunctuation() {
        #expect(normalise("ABC 123_.") == "abc123_.")
    }

    @Test("preserves allowed characters")
    func preservesAllowedChars() {
        #expect(normalise("abc123_.") == "abc123_.")
    }

    @Test("empty string stays empty")
    func emptyStaysEmpty() {
        #expect(normalise("") == "")
    }
}

@Suite("Username validation — syncValidate")
struct SyncValidateTests {

    @Test("two characters → helperTooShort")
    func twoCharsIsHelperTooShort() {
        #expect(syncValidate("ab") == .helperTooShort)
    }

    @Test("empty string → helperTooShort")
    func emptyStringIsHelperTooShort() {
        #expect(syncValidate("") == .helperTooShort)
    }

    @Test("three characters → nil (falls through to availability)")
    func threeCharsIsNil() {
        #expect(syncValidate("abc") == nil)
    }

    @Test("exactly 20 characters → nil")
    func twentyCharsIsNil() {
        #expect(syncValidate(String(repeating: "a", count: 20)) == nil)
    }

    @Test("21 characters → errorTooLong")
    func twentyOneCharsIsErrorTooLong() {
        #expect(syncValidate(String(repeating: "a", count: 21)) == .errorTooLong)
    }

    @Test("hyphen not in allowed chars → errorFormat")
    func hyphenIsErrorFormat() {
        #expect(syncValidate("bad-name") == .errorFormat)
    }

    @Test("valid lowercase name → nil")
    func validLowercaseNameIsNil() {
        #expect(syncValidate("jordan") == nil)
    }

    @Test("dots and underscores are allowed")
    func dotsAndUnderscoresAllowed() {
        #expect(syncValidate("j.or_dan") == nil)
    }
}
