//
//  PhotoStepView.swift
//  wristband
//
//  Name and photo (design/v8/You.dc.html). The username was picked on the screen before.
//

import PhotosUI
import SwiftUI

struct PhotoStepView: View {

    private static let progressStripHeight: CGFloat = 52
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34
    private static let photoTopGap: CGFloat = 34
    private static let captionTopGap: CGFloat = 12
    private static let nameTopGap: CGFloat = 26

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: PhotoStepViewModel
    private let onDone: () -> Void

    init(userID: UUID?, onDone: @escaping () -> Void) {
        _viewModel = State(initialValue: PhotoStepViewModel(
            avatars: SupabaseAvatarStore(client: SupabaseClientProvider.shared),
            profiles: SupabaseProfileWriter(client: SupabaseClientProvider.shared),
            userID: userID
        ))
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: an injected view model keeps them offline.
    init(viewModel: PhotoStepViewModel, onDone: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onDone = onDone
    }
#endif

    var body: some View {
        @Bindable var viewModel = viewModel

        GeometryReader { geometry in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    OnboardingTopBar(current: OnboardingStep.photo.progressPosition, isLocked: viewModel.phase == .saving, skipHint: "Skips adding a photo and name", onSkip: onDone)

                    VStack(alignment: .leading, spacing: 0) {
                        OnboardingTitle(title: "Who's collecting?", subtitle: "This is how friends will find you.")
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

    private func photoBlock(selection: Binding<PhotosPickerItem?>) -> some View {
        let image = viewModel.previewImage
        let isProcessing = viewModel.phase == .processingPhoto
        return VStack(spacing: 0) {
            PhotosPicker(selection: selection, matching: .images, preferredItemEncoding: .compatible) {
                AvatarPickerCircle(image: image, isProcessing: isProcessing, style: ringStyle)
            }
            .buttonStyle(.wbPress)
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

    /// Your own colour, before the first show gives you one.
    private var ringStyle: BandStyle { BandStyle(seed: viewModel.userID?.uuidString ?? "") }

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
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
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
