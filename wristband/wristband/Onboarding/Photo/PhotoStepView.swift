//
//  PhotoStepView.swift
//  wristband
//
//  A10 Photo and name (F9-02b), "Step 2 of 6".
//  Design reference: design/v4/screens/V4Photo.dc.html. Layout mirrors UsernameView:
//  GeometryReader + ScrollView, content minHeight, Spacer, bottom-anchored Continue.
//  Off-grid values (10 / 12 / 26 / 34) are HTML values per the 2026-11-14 rule.
//

import PhotosUI
import SwiftUI

struct PhotoStepView: View {

    /// Height of the progress strip. V4Photo: 44px.
    private static let progressStripHeight: CGFloat = 44
    private static let contentTopPadding: CGFloat = 12     // V4Photo: padding 12px 20px 34px
    private static let contentBottomPadding: CGFloat = 34
    private static let subtitleTopGap: CGFloat = 10        // V4Photo: margin-top 10px
    private static let photoTopGap: CGFloat = 34           // V4Photo: margin-top 34px
    private static let captionTopGap: CGFloat = 12         // V4Photo: margin-top 12px
    private static let nameTopGap: CGFloat = 26            // V4Photo: margin-top 26px

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: PhotoStepViewModel
    private let onBack: () -> Void
    private let onDone: () -> Void

    init(userID: UUID?, onBack: @escaping () -> Void, onDone: @escaping () -> Void) {
        _viewModel = State(initialValue: PhotoStepViewModel(
            avatars: SupabaseAvatarStore(client: SupabaseClientProvider.shared),
            profiles: SupabaseProfileWriter(client: SupabaseClientProvider.shared),
            userID: userID
        ))
        self.onBack = onBack
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: an injected view model keeps them offline.
    init(viewModel: PhotoStepViewModel, onBack: @escaping () -> Void = {}, onDone: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onBack = onBack
        self.onDone = onDone
    }
#endif

    var body: some View {
        @Bindable var viewModel = viewModel

        GeometryReader { geometry in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    OnboardingProgressDots(
                        current: OnboardingStep.photo.progressPosition ?? 2,
                        total: OnboardingProgress.totalSteps,
                        leading: { backButton },
                        trailing: {
                            OnboardingSkipButton(hint: "Skips adding a photo and name", action: onDone)
                                .disabled(viewModel.phase == .saving)
                        }
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        headerBlock
                        photoBlock(selection: $viewModel.pickerItem)
                        nameBlock(name: $viewModel.name)
                        Spacer(minLength: 0)
                        saveErrorBlock
                        continueButton
                    }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Self.contentTopPadding)
                    .padding(.bottom, Self.contentBottomPadding)
                    .frame(minHeight: geometry.size.height - Self.progressStripHeight)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.wbPaper)
        .onChange(of: viewModel.pickerItem) { _, item in
            Task { await viewModel.pick(item) }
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
        .disabled(viewModel.phase == .saving)
        .accessibilityLabel("Back")
        .accessibilityHint("Returns to the introduction")
    }

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(dynamicTypeSize.isAccessibilitySize ? "Add a photo and your name." : "Add a photo\nand your name.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            Text("So friends recognise you. Both are optional.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Self.subtitleTopGap)
        }
        .accessibilityElement(children: .combine)
    }

    private func photoBlock(selection: Binding<PhotosPickerItem?>) -> some View {
        let image = viewModel.previewImage
        let isProcessing = viewModel.phase == .processingPhoto
        return VStack(spacing: 0) {
            PhotosPicker(selection: selection, matching: .images, preferredItemEncoding: .compatible) {
                AvatarPickerCircle(image: image, isProcessing: isProcessing)
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canContinue)
            .accessibilityLabel(pickerLabel)
            .accessibilityValue(viewModel.hasPhoto ? "Photo selected" : "")
            .accessibilityHint("Opens the photo picker")

            captionLine
                .padding(.top, Self.captionTopGap)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Self.photoTopGap)
    }

    private var pickerLabel: String {
        if viewModel.phase == .processingPhoto { return "Loading photo" }
        return viewModel.hasPhoto ? "Change photo" : "Choose a photo"
    }

    @ViewBuilder
    private var captionLine: some View {
        if let message = viewModel.photoError {
            Text(message)
                .wbType(.caption)
                .foregroundStyle(Color.wbDanger)
                .multilineTextAlignment(.center)
                .accessibilityLabel("Error, \(message)")
                .accessibilityAddTraits(.updatesFrequently)
        } else {
            Text(dynamicTypeSize.isAccessibilitySize
                 ? "Opens the photo picker. Wristband only sees the photo you choose."
                 : "Opens the photo picker. Wristband only\nsees the photo you choose.")
                .wbType(.caption)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private func nameBlock(name: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Name")
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)

            FillTextField(text: name, label: "Name", hint: "Optional. Friends see this instead of your username.")
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .padding(.top, Spacing.xs)
        }
        .padding(.top, Self.nameTopGap)
    }

    @ViewBuilder
    private var saveErrorBlock: some View {
        if let message = viewModel.saveError {
            Text(message)
                .wbType(.meta)
                .foregroundStyle(Color.wbDanger)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Spacing.sm)
                .accessibilityLabel("Error, \(message)")
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private var continueButton: some View {
        Button(viewModel.phase == .saving ? "Saving\u{2026}" : "Continue") {
            Task { if await viewModel.save() { onDone() } }
        }
        .buttonStyle(.wbInk)
        .disabled(!viewModel.canContinue)
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewAvatars: AvatarStoring {
    var fails = false
    var stalls = false
    func upload(_ jpeg: Data, for userID: UUID) async throws -> String {
        if stalls { try await Task.sleep(for: .seconds(600)) }
        if fails { throw AccountDeleterError.notConfigured }
        return "path"
    }
    func removeAll(for userID: UUID, keeping: String?) async throws {}
}

private struct PreviewProfiles: ProfileWriting {
    func update(userID: UUID, displayName: String?, avatarPath: String?) async throws {}
}

private enum PreviewState { case empty, photoPicked, nameTyped, photoAndName, photoError, uploading, error }

@MainActor
private func previewStep(_ state: PreviewState) -> PhotoStepView {
    let viewModel = PhotoStepViewModel(
        avatars: PreviewAvatars(fails: state == .error, stalls: state == .uploading),
        profiles: PreviewProfiles(),
        userID: UUID(),
        processor: { data in
            if data.isEmpty { throw AvatarImage.Failure.unreadable }
            return data
        }
    )
    let hasName = [.nameTyped, .photoAndName, .uploading, .error].contains(state)
    let hasPhoto = [.photoPicked, .photoAndName, .uploading, .error].contains(state)
    if hasName { viewModel.name = "Jordan" }
    Task {
        if hasPhoto, let data = PreviewImage.sample.jpegData(compressionQuality: 0.8) {
            await viewModel.usePhoto(data: data)
        }
        if state == .photoError { await viewModel.usePhoto(data: Data()) }
        if state == .uploading || state == .error { _ = await viewModel.save() }
    }
    return PhotoStepView(viewModel: viewModel)
}

#Preview("PhotoStepView — empty") { previewStep(.empty) }
#Preview("PhotoStepView — photo picked") { previewStep(.photoPicked) }
#Preview("PhotoStepView — name typed") { previewStep(.nameTyped) }
#Preview("PhotoStepView — photo and name") { previewStep(.photoAndName) }
#Preview("PhotoStepView — photo error") { previewStep(.photoError) }
#Preview("PhotoStepView — uploading") { previewStep(.uploading) }
#Preview("PhotoStepView — save error") { previewStep(.error) }
#Preview("PhotoStepView — AX5") {
    previewStep(.error).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("PhotoStepView — Reduce Motion") {
    previewStep(.photoPicked).environment(\.wbReduceMotion, true)
}
#endif
