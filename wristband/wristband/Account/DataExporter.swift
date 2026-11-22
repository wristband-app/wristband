//
//  DataExporter.swift
//  wristband
//
//  Settings → Download my data. Calls `export_my_data()` (20261121140000_export_my_data.sql)
//  and writes the JSON to a temporary file the user can save or share.
//

import Foundation
import Supabase

protocol DataExporting: Sendable {
    /// Raw JSON of everything Wristband stores about the signed-in user.
    func exportMyData() async throws -> Data
}

enum DataExportError: Error, Equatable {
    case notConfigured
}

struct SupabaseDataExporter: DataExporting {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    static var live: SupabaseDataExporter { .init(client: SupabaseClientProvider.shared) }

    func exportMyData() async throws -> Data {
        guard let client, client.auth.currentUser != nil else { throw DataExportError.notConfigured }
        return try await client.rpc("export_my_data").execute().data
    }
}

enum DataExportFile {
    /// Pretty-prints `json` (falls back to the raw bytes) into `wristband-data-YYYY-MM-DD.json`
    /// in the temporary directory and returns its URL.
    nonisolated static func write(_ json: Data, now: Date = .now, directory: URL = FileManager.default.temporaryDirectory) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let url = directory.appendingPathComponent("wristband-data-\(formatter.string(from: now)).json")
        var output = json
        if let object = try? JSONSerialization.jsonObject(with: json),
           let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) {
            output = pretty
        }
        try output.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

#if DEBUG
struct PreviewDataExporter: DataExporting {
    var fails = false
    func exportMyData() async throws -> Data {
        try await Task.sleep(for: .milliseconds(500))
        if fails { throw DataExportError.notConfigured }
        return Data(#"{"format":"wristband-export-v1","wristbands":[]}"#.utf8)
    }
}
#endif
