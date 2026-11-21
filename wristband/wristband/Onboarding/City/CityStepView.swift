//
//  CityStepView.swift
//  wristband
//
//  A12 Where do you see shows? (F9-04), "Step 4 of 6".
//  Design reference: design/v4/screens/V4City.dc.html. "Use my current location" is deferred.
//  Off-grid values are HTML values per the 2026-11-14 rule.
//

import SwiftUI

struct CityStepView: View {

    private static let subtitleTopGap: CGFloat = 10
    private static let searchTopGap: CGFloat = 18
    private static let searchHeight: CGFloat = 48
    private static let focusStroke: CGFloat = 1.5
    private static let listTopGap: CGFloat = 8
    private static let rowMinHeight: CGFloat = 56
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var checkDisc: CGFloat = 26
    @State private var viewModel: CityStepViewModel
    @FocusState private var isSearchFocused: Bool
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
            OnboardingProgressDots(
                current: OnboardingStep.city.progressPosition ?? 4,
                total: OnboardingProgress.totalSteps,
                leading: { backButton },
                trailing: {
                    OnboardingSkipButton(hint: "Skips choosing a city", action: onDone)
                        .disabled(viewModel.controlsLocked)
                }
            )

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    headerBlock
                    searchField(text: $viewModel.query)
                        .padding(.top, Self.searchTopGap)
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

    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .wbType(.title)
                .fontWeight(.semibold)
                .foregroundStyle(Color.wbInk)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(viewModel.controlsLocked)
        .accessibilityLabel("Back")
        .accessibilityHint("Returns to favourite artists")
    }

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(dynamicTypeSize.isAccessibilitySize ? "Where do you see shows?" : "Where do you\nsee shows?")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            Text("We'll start your Feed with what's on near you.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Self.subtitleTopGap)
        }
        .accessibilityElement(children: .combine)
    }

    private func searchField(text: Binding<String>) -> some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .wbType(.headline)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)
            TextField("", text: text, prompt: Text("Search cities").foregroundStyle(Color.wbSecondary))
                .wbType(.introBody)
                .foregroundStyle(Color.wbInk)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .accessibilityLabel("Search cities")
        }
        .padding(.horizontal, Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: Self.searchHeight)
        .background(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous).fill(Color.wbFill)
        )
        .overlay {
            if isSearchFocused {
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(Color.wbInk, lineWidth: Self.focusStroke)
            }
        }
    }

    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(viewModel.rows) { row in
                cityRow(row)
                Rectangle().fill(Color.wbHairline).frame(height: 1)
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
                            .foregroundStyle(Color.wbSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(systemName: "checkmark")
                        .wbType(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(Color.wbPaper)
                        .frame(width: checkDisc, height: checkDisc)
                        .background(Circle().fill(Color.wbInk))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: Self.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
