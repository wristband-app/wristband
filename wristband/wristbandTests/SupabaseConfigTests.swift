//
//  SupabaseConfigTests.swift
//  wristbandTests
//
//  Unit tests for SupabaseConfig.resolve(info:env:).
//  Pure function; no network, no Bundle, no ProcessInfo.
//

import Foundation
import Testing
@testable import wristband

@MainActor
@Suite("SupabaseConfig")
struct SupabaseConfigTests {

    // MARK: - Info takes precedence over env

    @Test("info values take precedence over env")
    func infoWinsOverEnv() throws {
        let resolved = try SupabaseConfig.resolve(
            info: [
                "SUPABASE_URL": "https://info.supabase.co",
                "SUPABASE_PUBLISHABLE_KEY": "info-key"
            ],
            env: [
                "SUPABASE_URL": "https://env.supabase.co",
                "SUPABASE_PUBLISHABLE_KEY": "env-key"
            ]
        )
        #expect(resolved.url.absoluteString == "https://info.supabase.co")
        #expect(resolved.key == "info-key")
    }

    // MARK: - Env fallback when info is empty

    @Test("env fallback when info is empty")
    func envFallbackWhenInfoEmpty() throws {
        let resolved = try SupabaseConfig.resolve(
            info: [
                "SUPABASE_URL": "",
                "SUPABASE_PUBLISHABLE_KEY": ""
            ],
            env: [
                "SUPABASE_URL": "https://env.supabase.co",
                "SUPABASE_PUBLISHABLE_KEY": "env-key"
            ]
        )
        #expect(resolved.url.absoluteString == "https://env.supabase.co")
        #expect(resolved.key == "env-key")
    }

    // MARK: - Missing throws

    @Test("missing SUPABASE_URL throws SupabaseConfigError.missing")
    func missingURLThrows() {
        #expect(throws: SupabaseConfig.SupabaseConfigError.self) {
            try SupabaseConfig.resolve(info: [:], env: [:])
        }
    }

    @Test("missing SUPABASE_PUBLISHABLE_KEY throws SupabaseConfigError.missing")
    func missingKeyThrows() {
        #expect(throws: SupabaseConfig.SupabaseConfigError.self) {
            try SupabaseConfig.resolve(
                info: ["SUPABASE_URL": "https://example.supabase.co"],
                env: [:]
            )
        }
    }

    // MARK: - Malformed URL

    @Test("malformed SUPABASE_URL throws SupabaseConfigError.missing")
    func malformedURLThrows() {
        #expect(throws: SupabaseConfig.SupabaseConfigError.self) {
            try SupabaseConfig.resolve(
                info: [
                    "SUPABASE_URL": "example.supabase.co",   // no scheme — URL(string:) produces nil scheme
                    "SUPABASE_PUBLISHABLE_KEY": "some-key"
                ],
                env: [:]
            )
        }
    }

    // MARK: - URL with no host

    @Test("URL with a scheme but no host throws SupabaseConfigError.missing")
    func noHostURLThrows() {
        #expect(throws: SupabaseConfig.SupabaseConfigError.self) {
            try SupabaseConfig.resolve(
                info: [
                    "SUPABASE_URL": "file:///supabase-config",   // scheme present, host empty
                    "SUPABASE_PUBLISHABLE_KEY": "some-key"
                ],
                env: [:]
            )
        }
    }

    // MARK: - Unexpanded xcconfig substitutions are skipped

    @Test("unexpanded xcconfig substitution falls through to env")
    func unexpandedSubstitutionFallsThrough() throws {
        let resolved = try SupabaseConfig.resolve(
            info: [
                "SUPABASE_URL": "$(SUPABASE_URL)",
                "SUPABASE_PUBLISHABLE_KEY": "$(SUPABASE_PUBLISHABLE_KEY)"
            ],
            env: [
                "SUPABASE_URL": "https://env.supabase.co",
                "SUPABASE_PUBLISHABLE_KEY": "env-key"
            ]
        )
        #expect(resolved.url.absoluteString == "https://env.supabase.co")
        #expect(resolved.key == "env-key")
    }
}
