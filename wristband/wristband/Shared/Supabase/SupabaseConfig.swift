//
//  SupabaseConfig.swift
//  wristband
//
//  Pure resolver for Supabase URL and publishable key.
//  Precedence: Info.plist (populated by xcconfig at build time) → process environment.
//  Injectable dictionaries make this fully testable without touching Bundle or ProcessInfo.
//

import Foundation

enum SupabaseConfig {

    struct Resolved {
        let url: URL
        let key: String
    }

    enum SupabaseConfigError: Error {
        case missing(String)
    }

    /// Pure resolver: Info.plist entries take precedence over process environment.
    /// Empty strings and unexpanded xcconfig substitutions (starting with `$(`) are
    /// treated as absent so the fallback source is tried.
    ///
    /// `nonisolated`: reads only from injected dictionaries — no actor state.
    nonisolated static func resolve(
        info: [String: String],
        env: [String: String]
    ) throws -> Resolved {
        let rawURL = effective(info["SUPABASE_URL"]) ?? effective(env["SUPABASE_URL"])
        let rawKey = effective(info["SUPABASE_PUBLISHABLE_KEY"]) ?? effective(env["SUPABASE_PUBLISHABLE_KEY"])

        guard let rawURL else {
            throw SupabaseConfigError.missing("SUPABASE_URL")
        }
        guard let rawKey else {
            throw SupabaseConfigError.missing("SUPABASE_PUBLISHABLE_KEY")
        }
        guard let url = URL(string: rawURL), url.scheme != nil, !(url.host ?? "").isEmpty else {
            throw SupabaseConfigError.missing("SUPABASE_URL is not a valid URL")
        }

        return Resolved(url: url, key: rawKey)
    }

    /// Convenience wrapper: reads Info.plist keys from a bundle, then falls back to env.
    /// `nonisolated`: Bundle and ProcessInfo reads are thread-safe.
    nonisolated static func resolveFromBundle(
        _ bundle: Bundle = .main,
        env: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> Resolved {
        var info: [String: String] = [:]
        if let value = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String {
            info["SUPABASE_URL"] = value
        }
        if let value = bundle.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String {
            info["SUPABASE_PUBLISHABLE_KEY"] = value
        }
        return try resolve(info: info, env: env)
    }

    // Returns nil when the value is empty or is an unexpanded xcconfig substitution.
    nonisolated private static func effective(_ value: String?) -> String? {
        guard let v = value, !v.isEmpty, !v.hasPrefix("$(") else { return nil }
        return v
    }
}
