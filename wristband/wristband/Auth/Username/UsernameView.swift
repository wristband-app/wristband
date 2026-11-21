//
//  UsernameView.swift
//  wristband
//
//  A09 Username — first-time user picks a handle (F1-04).
//  Design reference: design/v4/screens/V4Username.dc.html
//  Spec: .pipeline/f1-username/spec.md
//
//  Layout mirrors the HTML flex structure (V4Username.dc.html):
//    • 44pt OnboardingProgressDots strip (step 1 of 6).
//    • GeometryReader + ScrollView so the flex spacer works at default text
//      sizes and content remains reachable at AX5 Dynamic Type.
//    • Spacer(minLength: 0) between suggestions and Continue to keep Continue
//      bottom-anchored at default sizes, mirroring the HTML `flex: 1` spacer.
//    • Off-grid values (10pt subtitle gap, 26pt field gap, 14pt suggestion gap,
//      34pt bottom inset) are HTML values per the 2026-11-14 design decision.
//
//  On successful save:
//    auth.currentUsername = savedUsername
//    auth.beginOnboarding(); router.advanceAfterUsernameSet(needsOnboarding:) → .onboarding
//    (or .shell when no user is available, e.g. previews)
//  The existing AppRootView cross-fade (.wbAnimation(Motion.standard, …)) handles
//  the transition; no new animation code is added here.
//

import SwiftUI

// MARK: - UsernameView

/// A09 Username screen. The user picks a case-insensitive handle, which is
/// validated locally and checked for availability against `public.profiles`.
///
/// Requires `AppRouter` and `AuthStore` in the SwiftUI environment (injected
/// by `wristbandApp` via `AppRootView`).
struct UsernameView: View {

    // MARK: - Layout constants
    // Off-grid values: V4Username.dc.html wins over the 4pt grid (2026-11-14 rule).

    /// Height of the OnboardingProgressDots strip. V4Username: 44px.
    private let progressStripHeight: CGFloat = 44
    /// Top padding of the content area. V4Username: padding-top: 12px.
    private let contentTopPadding: CGFloat = 12
    /// Bottom inset below the Continue button. V4Username: padding-bottom: 34px.
    private let contentBottomPadding: CGFloat = 34
    /// Gap between title and subtitle. V4Username: margin-top: 10px.
    private let subtitleTopGap: CGFloat = 10
    /// Gap between subtitle and the field label block. V4Username: margin-top: 26px.
    private let fieldSectionTopGap: CGFloat = 26
    /// Gap between field message and suggestion block. V4Username: margin-top: 14px.
    private let suggestionsTopGap: CGFloat = 14

    // MARK: - Environment

    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    // MARK: - Private state

    @State private var viewModel: UsernameViewModel

    // MARK: - Init

    init() {
        _viewModel = State(initialValue: UsernameViewModel(
            checker: SupabaseUsernameChecker(client: SupabaseClientProvider.shared)
        ))
    }

#if DEBUG
    /// Preview / test init. Injects a pre-configured view model so previews are
    /// offline and show a deterministic state without touching the network.
    init(viewModel: UsernameViewModel) {
        _viewModel = State(initialValue: viewModel)
    }
#endif

    @FocusState private var isFieldFocused: Bool

    // MARK: - Body

    var body: some View {
        @Bindable var viewModel = viewModel

        GeometryReader { geometry in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    OnboardingProgressDots(current: OnboardingProgress.usernamePosition,
                                           total: OnboardingProgress.totalSteps)

                    contentBlock(
                        inputBinding: $viewModel.input,
                        minHeight: geometry.size.height - progressStripHeight
                    )
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.wbPaper)
        .onChange(of: viewModel.input, initial: false) { _, newValue in
            viewModel.onInputChange(newValue)
        }
        .onAppear {
            #if DEBUG
            if auth.currentUser == nil {
                assertionFailure("UsernameView appeared with no current user — routing invariant violated")
            }
            #endif
            // Delay focus so VoiceOver reads title → subtitle → field label first.
            Task {
                try? await Task.sleep(for: .milliseconds(200))
                isFieldFocused = true
            }
        }
    }

    // MARK: - Content block

    @ViewBuilder
    private func contentBlock(
        inputBinding: Binding<String>,
        minHeight: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBlock
            fieldSection(inputBinding: inputBinding)
            suggestionsSection
            Spacer(minLength: 0)
            saveErrorBlock
            continueButton
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, contentTopPadding)
        .padding(.bottom, contentBottomPadding)
        .frame(minHeight: minHeight)
    }

    // MARK: - Header

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Title: "Pick a username." — two lines, ExtraBold largeTitle.
            Text("Pick a\nusername.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Subtitle.
            Text("This is how friends find you. You can change it later.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, subtitleTopGap)
        }
        // Combine title + subtitle into one VoiceOver element.
        .accessibilityElement(children: .combine)
    }

    // MARK: - Field section

    @ViewBuilder
    private func fieldSection(inputBinding: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // "USERNAME" overline label.
            Text("Username")
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)

            // Fill-box text field.
            UsernameField(
                text: inputBinding,
                isError: viewModel.fieldIsError,
                isFocused: $isFieldFocused
            )
            .padding(.top, Spacing.xs)

            // Inline helper / error / status message.
            messageLine
                .padding(.top, Spacing.xs)
        }
        .padding(.top, fieldSectionTopGap)
    }

    // MARK: - Message line

    private var messageLine: some View {
        let (text, color, isError) = messageContent
        return Text(text)
            .wbType(.meta)
            .foregroundStyle(color)
            .lineLimit(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.updatesFrequently)
            // Prefix "Error, " in error states so colour never carries meaning alone.
            .accessibilityLabel(isError ? "Error, \(text)" : text)
    }

    /// Derives message copy, colour, and error flag from the current state.
    private var messageContent: (text: String, color: Color, isError: Bool) {
        switch viewModel.state {
        case .helperTooShort:
            return ("Use at least 3 characters.", Color.wbSecondary, false)
        case .errorTooLong:
            return ("Keep it to 20 characters or fewer.", Color.wbDanger, true)
        case .errorFormat:
            return ("Lowercase letters, numbers, dots and underscores only.", Color.wbDanger, true)
        case .checking:
            return ("Checking\u{2026}", Color.wbSecondary, false)
        case .available:
            return ("Available", Color.wbAvailable, false)
        case .taken:
            return ("@\(viewModel.input) is taken. Try one of these.", Color.wbDanger, true)
        case .checkError:
            return ("Can\u{2019}t reach server. Try again.", Color.wbSecondary, false)
        case .savingError:
            // savingError message is shown above the CTA in saveErrorBlock.
            return ("", Color.clear, false)
        }
    }

    // MARK: - Suggestions

    @ViewBuilder
    private var suggestionsSection: some View {
        if case .taken(let suggestions) = viewModel.state, !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                // "AVAILABLE" overline.
                Text("Available")
                    .wbType(.overline)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityHidden(true)

                // Pills: wrap to new row at AX5 Dynamic Type sizes.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.xs) {
                        pillButtons(suggestions)
                    }
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        pillButtons(suggestions)
                    }
                }
                .padding(.top, 10) // V4Username: margin-top: 10px
            }
            .padding(.top, suggestionsTopGap)
        }
    }

    @ViewBuilder
    private func pillButtons(_ suggestions: [String]) -> some View {
        ForEach(suggestions, id: \.self) { suggestion in
            Button {
                viewModel.input = suggestion
                viewModel.onInputChange(suggestion)
            } label: {
                Text("@\(suggestion)")
            }
            .buttonStyle(.wbPill)
            .accessibilityLabel("Use \(suggestion)")
        }
    }

    // MARK: - Save error

    @ViewBuilder
    private var saveErrorBlock: some View {
        if case .savingError(let message) = viewModel.state {
            Text(message)
                .wbType(.meta)
                .foregroundStyle(Color.wbDanger)
                .lineLimit(nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Spacing.sm)
                .accessibilityLabel("Error, \(message)")
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    // MARK: - Continue button

    private var continueButton: some View {
        Button("Continue") {
            Task { await continueAction() }
        }
        .buttonStyle(.wbInk)
        .disabled(!viewModel.canContinue)
    }

    private func continueAction() async {
        await viewModel.save(auth: auth) {
            auth.beginOnboarding()
            router.advanceAfterUsernameSet(needsOnboarding: auth.needsOnboarding)
        }
    }
}

// MARK: - Previews
// Previews use the DEBUG-only preview init, so they compile out of Release.
#if DEBUG
// All previews inject a pre-configured UsernameViewModel so they are offline
// (no network calls) and show a deterministic state.

#Preview("UsernameView — Available") {
    let vm = UsernameViewModel(previewState: .available, previewInput: "myhandle")
    UsernameView(viewModel: vm)
        .environment(AppRouter())
        .environment(AuthStore(client: nil))
}

#Preview("UsernameView — Taken with suggestions") {
    let vm = UsernameViewModel(
        previewState: .taken(suggestions: ["jordan27", "jordan_live", "jordan.1"]),
        previewInput: "jordan"
    )
    UsernameView(viewModel: vm)
        .environment(AppRouter())
        .environment(AuthStore(client: nil))
}

#Preview("UsernameView — AX5") {
    let vm = UsernameViewModel(
        previewState: .taken(suggestions: ["jordan27", "jordan_live", "jordan.1"]),
        previewInput: "jordan"
    )
    UsernameView(viewModel: vm)
        .environment(AppRouter())
        .environment(AuthStore(client: nil))
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("UsernameView — Reduce Motion") {
    let vm = UsernameViewModel(previewState: .available, previewInput: "myhandle")
    UsernameView(viewModel: vm)
        .environment(AppRouter())
        .environment(AuthStore(client: nil))
        .environment(\.wbReduceMotion, true)
}
#endif
