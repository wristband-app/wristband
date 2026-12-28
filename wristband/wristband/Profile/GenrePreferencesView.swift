import SwiftUI

struct GenrePreferencesView: View {
    @State private var model: GenrePreferences
    @Environment(\.dismiss) private var dismiss
    private let inSheet: Bool

    init(store: (any GenrePreferenceStore)? = nil, inSheet: Bool = false) {
        self.inSheet = inSheet
        _model = State(initialValue: GenrePreferences(store: store ?? SupabaseGenrePreferenceStore()))
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                SkeletonRows(count: 8, avatar: nil, label: "Loading genres")
                    .padding(Spacing.lg)
                    .frame(maxHeight: .infinity, alignment: .top)
            case .failed:
                VStack(spacing: Spacing.md) {
                    Text("Couldn’t load your genres.").wbType(.body)
                    Button("Try again") { Task { await model.load() } }
                        .buttonStyle(WBPillButtonStyle(.fill))
                }
            case .loaded:
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("Choose the music you like for your picks in Explore. Only you can see your choices.")
                            .wbType(.body)
                            .foregroundStyle(Color.wbSecondary)
                        ForEach(model.choices, id: \.self) { genre in
                            let selected = model.selected.contains(genre)
                            let saving = model.saving.contains(genre)
                            Button {
                                Task { await model.toggle(genre) }
                            } label: {
                                HStack {
                                    Text(Self.title(genre)).wbType(.body)
                                    Spacer()
                                    if saving {
                                        ProgressView()
                                    } else {
                                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                            .accessibilityHidden(true)
                                    }
                                }
                                .frame(minHeight: Spacing.touchTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(saving)
                            .accessibilityValue(saving ? "Saving" : selected ? "Selected" : "Not selected")
                            Divider()
                        }
                    }
                    .padding(Spacing.lg)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.wbInk)
        .background(Color.wbPaper)
        .navigationTitle("Music genres")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(inSheet && !model.saving.isEmpty)
        .toolbar {
            if inSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .disabled(!model.saving.isEmpty)
                }
            }
        }
        .wbToast(Bindable(model).toast)
        .task { await model.load() }
    }

    private static func title(_ genre: String) -> String {
        switch genre {
        case "r&b": "R&B"
        case "hip-hop/rap": "Hip-hop / Rap"
        case "dance/electronic": "Dance / Electronic"
        default: genre.capitalized
        }
    }
}

#if DEBUG
struct PreviewGenreStore: GenrePreferenceStore {
    func genres() async throws -> Set<String> { ["alternative", "rock"] }
    func set(_ genre: String, selected: Bool) async throws {}
}

#Preview("Music genres AX5") {
    NavigationStack { GenrePreferencesView(store: PreviewGenreStore()) }
        .dynamicTypeSize(.accessibility5)
}

#Preview("Onboarding genres") {
    NavigationStack { GenrePreferencesView(store: PreviewGenreStore(), inSheet: true) }
}
#endif
