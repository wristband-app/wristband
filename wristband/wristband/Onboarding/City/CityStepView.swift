//
//  CityStepView.swift
//  wristband
//
//  City, typed or from your location (design/v8/City.dc.html).
//

import SwiftUI

struct CityStepView: View {

    private static let listTopGap: CGFloat = 8
    private static let rowMinHeight: CGFloat = 64
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34

    @State private var viewModel: CityStepViewModel
    private let onBack: () -> Void
    private let onDone: () -> Void

    init(userID: UUID?, onBack: @escaping () -> Void, onDone: @escaping () -> Void) {
        _viewModel = State(initialValue: CityStepViewModel(
            store: SupabaseCityStore(client: SupabaseClientProvider.shared),
            userID: userID
        ))
        self.onBack = onBack
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: an injected view model keeps them offline.
    init(viewModel: CityStepViewModel, onBack: @escaping () -> Void = {}, onDone: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onBack = onBack
        self.onDone = onDone
    }
#endif

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(spacing: 0) {
            OnboardingTopBar(current: OnboardingStep.city.progressPosition, isLocked: viewModel.controlsLocked, onBack: onBack, skipHint: "Skips choosing a city", onSkip: onDone)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    OnboardingTitle(title: "Where do you go out?", subtitle: "So we can show what's on nearby.")
                    locationButton
                        .padding(.top, Spacing.lg)
                    WBSearchField(text: $viewModel.query, prompt: "Search cities", label: "Search cities")
                        .padding(.top, Spacing.sm)
                    list
                        .padding(.top, Self.listTopGap)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Self.contentTopPadding)
                .padding(.bottom, Spacing.md)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .task { await viewModel.load() }
        .task(id: viewModel.query) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled, let text = viewModel.resultAnnouncement {
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }

    // MARK: - Pieces

    private var locationButton: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Button { Task { await viewModel.useLocation() } } label: {
                Label(viewModel.isLocating ? "Finding you\u{2026}" : "Use my location", systemImage: "location.fill")
            }
            .buttonStyle(.wbInk)
            .disabled(viewModel.isLocating || viewModel.controlsLocked)
            .accessibilityHint("Finds your city, and lets Explore show what's near you")
            if let note = viewModel.locationNote {
                Text(note)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .wbAnimation(Motion.standard, value: viewModel.locationNote)
    }

    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(viewModel.rows) { row in
                cityRow(row)
            }
        }
    }

    private func cityRow(_ row: CityStepViewModel.Row) -> some View {
        let isSelected = viewModel.isSelected(row)
        return Button { viewModel.select(row) } label: {
            HStack(spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(row.isFreeText ? "Use \u{201C}\(row.name)\u{201D}" : row.name)
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                    if let subtitle = row.subtitle {
                        Text(subtitle)
                            .wbType(.meta)
                            .foregroundStyle(isSelected ? Color.wbInk : Color.wbSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(systemName: "checkmark")
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityHidden(true)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: Self.rowMinHeight)
            .background(isSelected ? Color.wbShowViolet : .clear, in: .rect(cornerRadius: Self.rowMinHeight / 2, style: .continuous))
            .contentShape(Rectangle())
            .wbAnimation(Motion.standard, value: isSelected)
        }
        .buttonStyle(.wbPress)
        .sensoryFeedback(Haptics.selection(), trigger: isSelected)
        .disabled(viewModel.controlsLocked)
        .accessibilityLabel(row.isFreeText ? "Use \(row.name) as your city"
                            : "\(row.name), \(row.subtitle ?? "")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if let message = viewModel.saveError {
                Text(message)
                    .wbType(.meta)
                    .foregroundStyle(Color.wbDanger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Spacing.sm)
                    .accessibilityLabel("Error, \(message)")
                    .accessibilityAddTraits(.updatesFrequently)
            }
            Button(viewModel.ctaTitle) {
                Task { if await viewModel.save() { onDone() } }
            }
            .buttonStyle(.wbInk)
            .disabled(!viewModel.canContinue)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Self.contentBottomPadding)
        .frame(maxWidth: .infinity)
        .background(Color.wbPaper)
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewStore: CityStoring {
    var city: String?
    var failsSave = false
    var stallsSave = false
    func load(userID: UUID) async throws -> String? { city }
    func save(userID: UUID, city: String) async throws {
        if stallsSave { try await Task.sleep(for: .seconds(600)) }
        if failsSave { throw CityStoreError.notConfigured }
    }
}

@MainActor
private func previewStep(query: String = "", city: String? = nil, failsSave: Bool = false, stallsSave: Bool = false) -> CityStepView {
    let viewModel = CityStepViewModel(
        store: PreviewStore(city: city, failsSave: failsSave, stallsSave: stallsSave), userID: UUID())
    viewModel.query = query
    Task {
        await viewModel.load()
        if failsSave || stallsSave { _ = await viewModel.save() }
    }
    return CityStepView(viewModel: viewModel)
}

#Preview("CityStepView — empty") { previewStep() }
#Preview("CityStepView — typed, selected") { previewStep(query: "Edm", city: "Edmonton") }
#Preview("CityStepView — saving") { previewStep(city: "Edmonton", stallsSave: true) }
#Preview("CityStepView — save error") { previewStep(city: "Edmonton", failsSave: true) }
#Preview("CityStepView — AX5") {
    previewStep(query: "Edm", city: "Edmonton").environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("CityStepView — Reduce Motion") {
    previewStep(city: "Edmonton").environment(\.wbReduceMotion, true)
}
#endif
