import Foundation
import Observation
import Supabase

@MainActor
protocol GenrePreferenceStore {
    func genres() async throws -> Set<String>
    func set(_ genre: String, selected: Bool) async throws
}

struct SupabaseGenrePreferenceStore: GenrePreferenceStore {
    private let client = SupabaseClientProvider.shared
    private let userID: UUID?

    init(userID: UUID? = SupabaseClientProvider.shared?.auth.currentUser?.id) {
        self.userID = userID
    }

    private enum Failure: Error { case unavailable }
    private struct Row: Decodable { let genre: String }

    func genres() async throws -> Set<String> {
        guard let client, let userID, client.auth.currentUser?.id == userID else { throw Failure.unavailable }
        let rows: [Row] = try await client.from("genre_preferences")
            .select("genre").eq("user_id", value: userID.uuidString).execute().value
        return Set(rows.map(\.genre))
    }

    func set(_ genre: String, selected: Bool) async throws {
        guard let client, let userID, client.auth.currentUser?.id == userID else { throw Failure.unavailable }
        let table = client.from("genre_preferences")
        if selected {
            try await table.upsert(["user_id": userID.uuidString, "genre": genre],
                                   onConflict: "user_id,genre", ignoreDuplicates: true).execute()
        } else {
            try await table.delete().eq("user_id", value: userID.uuidString).eq("genre", value: genre).execute()
        }
    }
}

@MainActor
@Observable
final class GenrePreferences {
    enum State { case loading, loaded, failed }
    private(set) var state: State = .loading
    private(set) var selected: Set<String> = []
    private(set) var saving: Set<String> = []
    var toast: WBToastContent?
    private let store: any GenrePreferenceStore

    private(set) var choices = [
        "alternative", "blues", "classical", "country", "dance/electronic", "folk",
        "hip-hop/rap", "indie rock", "jazz", "latin", "metal", "pop", "r&b", "reggae", "rock"
    ]

    init(store: any GenrePreferenceStore) { self.store = store }

    func load() async {
        guard state != .loaded else { return }
        state = .loading
        do {
            selected = try await store.genres()
            choices = selected.union(choices).sorted()
            state = .loaded
        } catch {
            state = .failed
        }
    }

    func toggle(_ genre: String) async {
        guard state == .loaded, saving.insert(genre).inserted else { return }
        defer { saving.remove(genre) }
        let adding = !selected.contains(genre)
        do {
            try await store.set(genre, selected: adding)
            if adding { selected.insert(genre) } else { selected.remove(genre) }
        } catch {
            toast = WBToastContent(message: "Couldn’t save \(genre). Try again.", variant: .error)
        }
    }
}
