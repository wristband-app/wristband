//
//  NotifyStepView.swift
//  wristband
//
//  A14 Know when it matters (F9-06).
//  Design reference: design/v4/screens/V4Notify.dc.html. Off-grid values are HTML values.
//  "Not now" never touches the notification centre.
//

import SwiftUI

struct NotifyStepView: View {

    private static let subtitleTopGap: CGFloat = 10      // V4Notify subtitle margin
    private static let cardsTopGap: CGFloat = 26         // V4Notify cards margin
    private static let cardsGap: CGFloat = 10            // V4Notify gap between cards
    private static let notNowHeight: CGFloat = 48        // V4Notify "Not now" height
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var viewModel: NotifyStepViewModel
    private let onBack: () -> Void
    private let onDone: () -> Void

    init(onBack: @escaping () -> Void, onDone: @escaping () -> Void) {
        _viewModel = State(initialValue: NotifyStepViewModel())
        self.onBack = onBack
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: an injected requester keeps them offline.
    init(viewModel: NotifyStepViewModel, onBack: @escaping () -> Void = {}, onDone: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onBack = onBack
        self.onDone = onDone
    }
#endif

    var body: some View {
        VStack(spacing: 0) {
            OnboardingProgressDots(
                current: OnboardingStep.notify.progressPosition ?? OnboardingProgress.totalSteps,
                total: OnboardingProgress.totalSteps,
                leading: { backButton },
                trailing: { OnboardingDotsPlaceholder() }
            )

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    headerBlock
                    VStack(spacing: Self.cardsGap) {
                        NotificationPreviewCard(title: "Were you at Night Fever last night?",
                                                message: "Log it while you remember the setlist.")
                        NotificationPreviewCard(title: "Maya was there too",
                                                message: "She gave Night Fever a 10. See her wristband.")
                    }
                    .padding(.top, Self.cardsTopGap)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Self.contentTopPadding)
                .padding(.bottom, Spacing.md)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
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
        .accessibilityLabel("Back")
        .accessibilityHint("Returns to location access")
    }

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(dynamicTypeSize.isAccessibilitySize ? "Know when it matters." : "Know when\nit matters.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            Text("Two kinds of notification, and you can change them any time in Settings.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Self.subtitleTopGap)
        }
        .accessibilityElement(children: .combine)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Button("Turn on notifications") {
                Task { if await viewModel.allow() { onDone() } }
            }
            .buttonStyle(.wbInk)
            .disabled(viewModel.isRequesting)
            .accessibilityHint("Asks iOS for permission to send notifications")

            Button(action: onDone) {
                Text("Not now")
                    .wbType(.linkRow)
                    .foregroundStyle(Color.wbInk)
                    .frame(maxWidth: .infinity, minHeight: Self.notNowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Continues without notifications")

            Text("iOS will ask you to confirm.")
                .wbType(.finePrint)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Self.contentBottomPadding)
        .frame(maxWidth: .infinity)
        .background(Color.wbPaper)
    }
}

// MARK: - Preview card

/// A sample of a notification the app can send. Decorative, so it is one combined VoiceOver element.
private struct NotificationPreviewCard: View {

    private static let horizontalPadding: CGFloat = 14   // V4Notify card padding
    private static let verticalPadding: CGFloat = 12     // V4Notify card padding
    private static let contentGap: CGFloat = 12          // V4Notify icon gap
    private static let iconSize: CGFloat = 36            // V4Notify app icon
    private static let iconRadius: CGFloat = 9           // V4Notify app icon radius
    private static let markSize: CGFloat = 24
    private static let markNativeSize: CGFloat = 132     // ThreeRingMark's own frame
    // V4Notify card shadow: blur 16 becomes SwiftUI radius 8.
    private static let shadowRadius: CGFloat = 8
    private static let shadowOffset: CGFloat = 6
    private static let shadowOpacity: Double = 0.06

    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: Self.contentGap) {
            RoundedRectangle(cornerRadius: Self.iconRadius, style: .continuous)
                .fill(Color.wbOrange)
                .frame(width: Self.iconSize, height: Self.iconSize)
                .overlay {
                    ThreeRingMark()
                        .scaleEffect(Self.markSize / Self.markNativeSize)
                        .frame(width: Self.markSize, height: Self.markSize)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text(title).wbType(.feedName).foregroundStyle(Color.wbInk)
                Text(message).wbType(.profileHandle).foregroundStyle(Color.wbInkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("now").wbType(.finePrint).foregroundStyle(Color.wbSecondary)
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, Self.verticalPadding)
        .background(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous).fill(Color.wbPaper))
        .overlay(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous)
            .strokeBorder(Color.wbHairline, lineWidth: 1))
        .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowOffset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example notification: \(title). \(message)")
    }
}

// MARK: - Previews

#if DEBUG
#Preview("NotifyStepView") {
    NotifyStepView(viewModel: NotifyStepViewModel(requester: PreviewNotificationRequester()))
}
#Preview("NotifyStepView, AX5") {
    NotifyStepView(viewModel: NotifyStepViewModel(requester: PreviewNotificationRequester()))
        .environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("NotifyStepView, Reduce Motion") {
    NotifyStepView(viewModel: NotifyStepViewModel(requester: PreviewNotificationRequester()))
        .environment(\.wbReduceMotion, true)
}
#endif
