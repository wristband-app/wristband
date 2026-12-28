//
//  ReportSheet.swift
//  wristband
//
//  Report a person or one of their wristbands. Opened from the Friend profile ••• menu.
//  Layout follows DeleteAccountSheet: title, short explainer, choices, one primary action and a
//  quiet cancel. After sending it confirms and says when reports are reviewed.
//

import SwiftUI

struct ReportSheet: View {

    @State private var viewModel: ReportViewModel
    @State private var didNotifyFinished = false
    /// Called with `true` when the person was also blocked, after the sheet closes.
    var onFinished: (Bool) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(target: ReportTarget, client: (any SafetyClient)? = nil, onFinished: @escaping (Bool) -> Void = { _ in }) {
        _viewModel = State(initialValue: ReportViewModel(target: target, client: client))
        self.onFinished = onFinished
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if viewModel.phase == .sent {
                    sentState
                } else {
                    form
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.wbPaper)
        .accessibilityAddTraits(.isModal)
        .interactiveDismissDisabled(viewModel.phase == .sending)
        .onDisappear { finishIfSent() }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Form

    @ViewBuilder
    private var form: some View {
        Text(viewModel.target.replyID != nil ? "Report this reply" : viewModel.target.wristbandID != nil ? "Report this wristband" : "Report \(viewModel.target.label)")
            .wbType(.profileName)
            .foregroundStyle(Color.wbInk)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, Spacing.lg)

        Text("Your report is private. \(viewModel.target.label) won't know who sent it.")
            .wbType(.introBody)
            .foregroundStyle(Color.wbInkMuted)
            .padding(.top, Spacing.sm)

        VStack(spacing: 0) {
            ForEach(ReportReason.allCases) { reason in
                reasonRow(reason)
                if reason != ReportReason.allCases.last {
                    Color.wbHairline.frame(height: 1)
                }
            }
        }
        .padding(.top, Spacing.md)

        TextField("Add details (optional)", text: $viewModel.details, axis: .vertical)
            .lineLimit(3...6)
            .wbType(.fieldInput)
            .foregroundStyle(Color.wbInk)
            .padding(Spacing.sm)
            .background(RoundedRectangle(cornerRadius: Radius.field, style: .continuous).fill(Color.wbFill))
            .accessibilityHint("Anything that helps us understand what happened. Up to \(ReportViewModel.detailsLimit) characters.")
            .padding(.top, Spacing.md)

        Toggle(isOn: $viewModel.alsoBlock) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Also block \(viewModel.target.label)")
                    .wbType(.body)
                    .foregroundStyle(Color.wbInk)
                Text("You won't see each other's profiles or wristbands.")
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
            }
        }
        .tint(Color.wbInk)
        .padding(.top, Spacing.md)

        if let message = viewModel.errorText {
            Label(message, systemImage: "exclamationmark.circle")
                .wbType(.caption)
                .foregroundStyle(Color.wbInputError)
                .padding(.top, Spacing.sm)
        }

        Button {
            Task { await viewModel.send() }
        } label: {
            if viewModel.phase == .sending {
                HStack(spacing: Spacing.sm) {
                    ProgressView().tint(.wbSecondary)
                    Text("Sending…")
                }
            } else {
                Text("Send report")
            }
        }
        .buttonStyle(.wbInk)
        .disabled(!viewModel.canSend)
        .accessibilityHint(viewModel.reason == nil ? "Choose a reason first." : "")
        .padding(.top, Spacing.lg)

        Button {
            dismiss()
        } label: {
            Text("Cancel")
                .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.wbTextInk)
        .disabled(viewModel.phase == .sending)
        .padding(.top, Spacing.xxs)
    }

    private func reasonRow(_ reason: ReportReason) -> some View {
        let isSelected = viewModel.reason == reason
        return Button {
            viewModel.reason = reason
        } label: {
            HStack(spacing: Spacing.sm) {
                Text(reason.title)
                    .wbType(.body)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.wbInk : Color.wbSecondary)
                    .imageScale(.large)
            }
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: Sent

    @ViewBuilder
    private var sentState: some View {
        Image(systemName: "checkmark.seal.fill")
            .font(.wbLargeTitle)
            .foregroundStyle(Color.wbInk)
            .accessibilityHidden(true)
            .padding(.top, Spacing.xl)

        Text("Thanks for telling us")
            .wbType(.profileName)
            .foregroundStyle(Color.wbInk)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, Spacing.sm)

        Text(viewModel.didBlock
             ? "We review every report within 24 hours. You've also blocked \(viewModel.target.label)."
             : "We review every report within 24 hours and remove anything that breaks our Terms.")
            .wbType(.introBody)
            .foregroundStyle(Color.wbInkMuted)
            .padding(.top, Spacing.sm)

        Button("Done") {
            finishIfSent()
            dismiss()
        }
        .buttonStyle(.wbInk)
        .padding(.top, Spacing.lg)
    }

    private func finishIfSent() {
        guard viewModel.phase == .sent, !didNotifyFinished else { return }
        didNotifyFinished = true
        onFinished(viewModel.didBlock)
    }
}

// MARK: - Previews

#if DEBUG
private let previewTarget = ReportTarget(userID: PreviewFollowsClient.maya, label: "@maya")

#Preview("Report — person") {
    Color.wbPaper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
        ReportSheet(target: previewTarget, client: PreviewSafetyClient())
    }
}

#Preview("Report — wristband, failing") {
    Color.wbPaper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
        ReportSheet(target: ReportTarget(userID: PreviewFollowsClient.maya, label: "@maya", wristbandID: UUID()),
                    client: PreviewSafetyClient(.failing))
    }
}

#Preview("Report — AX5") {
    Color.wbPaper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
        ReportSheet(target: previewTarget, client: PreviewSafetyClient())
            .environment(\.dynamicTypeSize, .accessibility5)
    }
}
#endif
