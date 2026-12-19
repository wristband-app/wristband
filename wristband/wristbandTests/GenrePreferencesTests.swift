import Testing
@testable import wristband

@MainActor
struct GenrePreferencesTests {
    private final class Store: GenrePreferenceStore {
        struct Offline: Error {}
        var offline = false
        var values: Set<String> = []
        func genres() async throws -> Set<String> {
            if offline { throw Offline() }
            return values
        }
        func set(_ genre: String, selected: Bool) async throws {
            if offline { throw Offline() }
            if selected { values.insert(genre) } else { values.remove(genre) }
        }
    }

    @Test func retryThenChooseAndRemoveLastGenre() async {
        let store = Store()
        store.offline = true
        let model = GenrePreferences(store: store)
        await model.load()
        #expect(model.state == .failed)
        store.offline = false
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.selected.isEmpty)
        await model.toggle("jazz")
        #expect(store.values == ["jazz"])
        #expect(model.selected == store.values)
        await model.toggle("jazz")
        #expect(store.values.isEmpty)
        #expect(model.selected.isEmpty)
    }

    @Test func savedGenreOutsideSuggestionsSurvivesFailedRemoval() async {
        let store = Store()
        store.values = ["shoegaze"]
        let model = GenrePreferences(store: store)
        await model.load()
        #expect(model.choices.contains("shoegaze"))
        store.offline = true
        await model.toggle("shoegaze")
        #expect(model.selected.contains("shoegaze"))
        #expect(model.saving.isEmpty)
        #expect(model.toast != nil)
        store.offline = false
        await model.toggle("shoegaze")
        #expect(model.selected.isEmpty)
        #expect(model.choices.contains("shoegaze"))
    }
}
