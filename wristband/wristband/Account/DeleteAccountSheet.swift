//
//  DeleteAccountSheet.swift
//  wristband
//
//  B20 Delete account (F10-05a), V4Delete. The user types their exact username to turn on
//  the danger Delete button. Apple accounts re-authorise first so the Apple link is revoked
//  (F10-05b). On success: clear local per-account data, then sign out.
//  The "Download my wristbands" callout is omitted (no export exists).
//

import Auth
import Supabase
import SwiftUI

// MARK: - DeleteAccountSheet

struct DeleteAccountSheet: View {

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var viewModel: DeleteAccountViewModel
    @FocusState private var isFieldFocused: Bool

    private static let keepButtonMinHeight: CGFloat = 50
    private static let fieldHint = "Type your username exactly to turn on Delete account."

    init(username: String?, wristbandCount: Int?, deleter: any AccountDeleter = Self.liveDeleter) {
        _viewModel = State(initialValue: DeleteAccountViewModel(username: username, wristbandCount: wristbandCount, deleter: deleter))
    }

    /// Apple re-auth first (a cancel deletes nothing), then wristband photos, avatars, the edge function.
    private static var liveDeleter: AppleReauthAccountDeleter {
        AppleReauthAccountDeleter(
            appleUserID: { AppleReauthAccountDeleter.appleUserID(from: SupabaseClientProvider.shared?.auth.currentUser) },
            reauthorize: { try await AppleReauthorizer().reauthorize() },
            makeInner: { code in
                WristbandPhotoCleanupAccountDeleter(
                    photos: SupabaseWristbandPhotoStore(client: SupabaseClientProvider.shared),
                    currentUserID: { SupabaseClientProvider.shared?.auth.currentUser?.id },
                    inner: AvatarCleanupAccountDeleter(
                        avatars: SupabaseAvatarStore(client: SupabaseClientProvider.shared),
                        currentUserID: { SupabaseClientProvider.shared?.auth.currentUser?.id },
                        inner: EdgeFunctionAccountDeleter(client: SupabaseClientProvider.shared, appleAuthorizationCode: code)
                    )
                )
            }
        )
    }

    /// Previews only: starts with a known username, typed text and phase.
    init(viewModel: DeleteAccountViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Delete your account?")
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.lg)

                Text(viewModel.bodyText)
                    .wbType(.introBody)
                    .foregroundStyle(Color.wbInkMuted)
                    .padding(.top, Spacing.sm)

                if !viewModel.didAttemptLoad {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.md)
                        .accessibilityLabel("Loading your account")
                } else if viewModel.username != nil {
                    Text(confirmPrompt)
                        .wbType(.body)
                        .foregroundStyle(Color.wbInkMuted)
                        .padding(.top, Spacing.md)
                        .padding(.bottom, Spacing.sm)

                    UsernameField(
                        text: $viewModel.input,
                        isError: false,
                        isFocused: $isFieldFocused,
                        hint: Self.fieldHint
                    )
                    .disabled(viewModel.isBusy)
                }

                if let message = viewModel.errorText {
                    Label(message, systemImage: "exclamationmark.circle")
                        .wbType(.caption)
                        .foregroundStyle(Color.wbInputError)
                        .padding(.top, Spacing.sm)
                }

                Button {
                    Task { await performDelete() }
                } label: {
                    if viewModel.isBusy {
                        HStack(spacing: Spacing.sm) {
                            ProgressView().tint(.wbSecondary)
                            Text("Deleting…")
                        }
                    } else {
                        Text("Delete account")
                    }
                }
                .buttonStyle(.wbDanger)
                .disabled(!viewModel.canDelete)
                .accessibilityLabel(viewModel.isBusy ? "Deleting account" : "Delete account")
                .accessibilityHint(!viewModel.canDelete && !viewModel.isBusy ? "Type your username above to turn this on." : "")
                .padding(.top, Spacing.lg)

                if isAppleAccount {
                    Text("You'll confirm with Apple to finish.")
                        .wbType(.caption)
                        .foregroundStyle(Color.wbInkMuted)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.sm)
                }

                Button {
                    dismiss()
                } label: {
                    Text("Keep my account")
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: Self.keepButtonMinHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.wbTextInk)
                .disabled(viewModel.isBusy)
                    .padding(.top, Spacing.xxs)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.wbPaper)
        .accessibilityAddTraits(.isModal)
        .interactiveDismissDisabled(viewModel.isBusy)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            if viewModel.username == nil {
                await auth.ensureProfileLoaded()
                viewModel.username = auth.currentUsername
            }
            viewModel.didAttemptLoad = true
        }
        .onChange(of: viewModel.phase) { _, phase in
            if case .failed(let message) = phase {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    /// Apple accounts get a re-auth prompt on Delete; the hint tells them first.
    private var isAppleAccount: Bool {
        AppleReauthAccountDeleter.appleUserID(from: auth.currentUser) != nil
    }

    private var confirmPrompt: AttributedString {
        var prompt = AttributedString("To confirm, type ")
        var handle = AttributedString("@\(viewModel.username ?? "")")
        handle.foregroundColor = .wbInk
        handle.inlinePresentationIntent = .stronglyEmphasized
        prompt.append(handle)
        return prompt
    }

    private func performDelete() async {
        // Captured first: the auth listener may clear currentUser once the refresh token is gone.
        let userID = auth.currentUser?.id
        guard await viewModel.delete() else { return }
        if let userID {
            AccountDataReset(pendingQueue: pendingStore).run(for: userID)
        }
        await auth.signOut(router: router)
    }
}

// MARK: - Previews

private struct StubDeleter: AccountDeleter {
    var fails = false
    func deleteMyAccount() async throws {
        if fails { throw AccountDeleterError.notConfigured }
        try await Task.sleep(for: .seconds(60))
    }
}

@MainActor
private func previewSheet(input: String, count: Int? = 24, failed: Bool = false, deleting: Bool = false) -> some View {
    let viewModel = DeleteAccountViewModel(username: "jordan", wristbandCount: count, deleter: StubDeleter(fails: failed))
    viewModel.input = input
    if failed || deleting {
        Task { _ = await viewModel.delete() }
    }
    return Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            DeleteAccountSheet(viewModel: viewModel)
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
        }
}

#Preview("Loading username") {
    let viewModel = DeleteAccountViewModel(username: nil, wristbandCount: 24, deleter: StubDeleter(), didAttemptLoad: false)
    return Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            DeleteAccountSheet(viewModel: viewModel)
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
        }
}
#Preview("Idle") { previewSheet(input: "") }
#Preview("Typed mismatch") { previewSheet(input: "Jordan") }
#Preview("Ready") { previewSheet(input: "jordan") }
#Preview("Deleting") { previewSheet(input: "jordan", deleting: true) }
#Preview("Error") { previewSheet(input: "jordan", failed: true) }
#Preview("AX5") {
    previewSheet(input: "jordan", failed: true)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Reduce Motion") {
    previewSheet(input: "jordan")
        .environment(\.wbReduceMotion, true)
}
