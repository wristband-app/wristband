//
//  WBToast.swift
//  wristband
//
//  Reusable toast component for confirmation messages (F2-04).
//  Used here first; reused in F4-04 (Undo after removing a wristband).
//
//  Design reference: design/v4/screens/V4States.dc.html line 134
//    — Ink (#0E0E11) surface, Paper label, min-height 52px, radius 16px,
//      16pt side inset, 44pt action target, drop-shadow 0 12 28 rgba(20,20,24,0.25).
//
//  Usage:
//    someView
//        .wbToast($viewModel.toast)
//
//  The modifier overlays the toast at the bottom of the view, auto-dismisses
//  after 4s (success) / 6s (error), posts a VoiceOver announcement on appear,
//  and uses Motion.standard with a Reduce Motion fallback baked in via .wbAnimation.
//

import SwiftUI
import Accessibility

// MARK: - WBToastContent

/// Data model for a `WBToast` overlay.
///
/// Equatable conformance ignores `action` because closures are not `Equatable`.
/// The `id` changes on every new construction so `wbAnimation` treats each new
/// toast as a distinct value and re-triggers the enter animation.
///
/// Note: if `action` is set in a future diff, the Equatable impl must still
/// ignore it — adding `action != nil` checks would compare by presence only,
/// which is not meaningful for animation purposes.
struct WBToastContent: Equatable, Identifiable {

    // MARK: - Variant

    /// Visual and behavioural variant.
    enum Variant {
        /// Confirmation. Auto-dismisses after 4 seconds.
        case success
        /// Failure. Auto-dismisses after 6 seconds (user needs more time to read).
        case error
        /// Confirmation with an Undo action. Auto-dismisses after 5 seconds
        /// (V4Motion "Remove a wristband").
        case undo
    }

    // MARK: - Properties

    /// Stable identity; a new `WBToastContent` always has a fresh UUID.
    let id = UUID()

    /// The message shown in the pill.
    let message: String

    /// Determines dismiss duration and future colour tinting.
    let variant: Variant

    /// Label for the trailing action pill, e.g. "Undo". `nil` for no action.
    let actionTitle: String?

    /// Callback for the trailing action pill.
    /// Not compared in `==` — closures are not `Equatable`.
    var action: (() -> Void)?

    /// Overrides the variant's auto-dismiss time. F4-04 stretches Undo to 10s for VoiceOver.
    let duration: TimeInterval?

    // MARK: - Init

    init(
        message: String,
        variant: Variant,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil,
        duration: TimeInterval? = nil
    ) {
        self.message = message
        self.variant = variant
        self.actionTitle = actionTitle
        self.action = action
        self.duration = duration
    }

    // MARK: - Equatable

    /// Compares by `id`, `message`, `variant`, and `actionTitle`.
    /// `action` is intentionally excluded — closures are not `Equatable`.
    static func == (lhs: WBToastContent, rhs: WBToastContent) -> Bool {
        lhs.id == rhs.id &&
        lhs.message == rhs.message &&
        lhs.variant == rhs.variant &&
        lhs.actionTitle == rhs.actionTitle
    }
}

// MARK: - Auto-dismiss durations

extension WBToastContent.Variant {
    /// Auto-dismiss duration in seconds. Success: 4s (confirmation only);
    /// error: 6s (user must read the failure message).
    var dismissDuration: TimeInterval {
        switch self {
        case .success: return 4.0
        case .error:   return 6.0
        case .undo:    return 5.0
        }
    }
}

// MARK: - WBToast view

/// Ink-surfaced toast pill. Rendered by `.wbToast(_:)`; not placed directly.
///
/// Layout: HStack — message text (expands) + optional trailing action pill.
/// With an action, the message and the button are separate accessibility elements.
struct WBToast: View {

    let content: WBToastContent

    var body: some View {
        if content.actionTitle == nil {
            pill
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(content.message)
        } else {
            pill.accessibilityElement(children: .contain)
        }
    }

    private var pill: some View {
        HStack(spacing: Spacing.sm) {
            Text(content.message)
                .wbType(.meta)
                .foregroundStyle(Color.wbPaper)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionTitle = content.actionTitle {
                Button {
                    content.action?()
                } label: {
                    Text(actionTitle)
                        .wbType(.pillLabel)
                        .foregroundStyle(Color.wbToastAction)
                        .padding(.horizontal, Spacing.sm) // V4States line 134: 12pt side padding
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, Spacing.md)
        .padding(.trailing, content.actionTitle != nil ? Spacing.xs : Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: 52) // V4States line 134 min-height: 52px; floor, not a cap
        .background(
            RoundedRectangle(cornerRadius: Radius.poster, style: .continuous)
                .fill(Color.wbInk)
        )
        // V4States line 134 drop shadow; off-grid, inline per spec
        .shadow(color: Color.wbInk.opacity(0.25), radius: 14, y: 6)
    }
}

// MARK: - .wbToast modifier

extension View {
    /// Overlays a `WBToast` anchored to the bottom of this view when
    /// `binding.wrappedValue != nil`.
    ///
    /// - Auto-dismisses after 4s for `.success`, 6s for `.error`, 5s for `.undo`
    ///   (or `content.duration` when set).
    /// - Posts a VoiceOver announcement on appear via
    ///   `AccessibilityNotification.Announcement` — the first use of this API
    ///   in the codebase.
    ///   See: https://developer.apple.com/documentation/accessibility/accessibilitynotification/announcement
    /// - Uses `Motion.standard` with the Reduce Motion fallback baked into
    ///   `.wbAnimation(_:value:)`.
    /// - Transition: `.move(edge: .bottom).combined(with: .opacity)` in normal
    ///   mode; plain `.opacity` under Reduce Motion.
    func wbToast(_ binding: Binding<WBToastContent?>) -> some View {
        modifier(WBToastModifier(binding: binding))
    }
}

// MARK: - WBToastModifier

private struct WBToastModifier: ViewModifier {

    @Binding var binding: WBToastContent?

    @State private var dismissTask: Task<Void, Never>?

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let toast = binding {
                        WBToast(content: toast)
                            .padding(.horizontal, Spacing.md)
                            .padding(.bottom, Spacing.lg)
                            .transition(toastTransition)
                    }
                }
            }
            .wbAnimation(Motion.standard, value: binding)
            .onChange(of: binding?.id) { _, newID in
                guard newID != nil else { return }
                postAnnouncement()
                scheduleDismiss()
            }
    }

    // MARK: - Transition

    private var toastTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .move(edge: .bottom).combined(with: .opacity)
    }

    // MARK: - VoiceOver announcement

    private func postAnnouncement() {
        guard let message = binding?.message else { return }
        // AccessibilityNotification.Announcement posts an announcement to VoiceOver
        // regardless of focus position, so the user hears the confirmation even if
        // focus is elsewhere. SwiftUI does not auto-announce overlay insertions.
        // Available: iOS 17+ (Accessibility framework).
        // Docs: https://developer.apple.com/documentation/accessibility/accessibilitynotification/announcement
        AccessibilityNotification.Announcement(message).post()
    }

    // MARK: - Auto-dismiss

    private func scheduleDismiss() {
        dismissTask?.cancel()
        guard let toast = binding else { return }
        let duration = toast.duration ?? toast.variant.dismissDuration
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            binding = nil
        }
    }
}

// MARK: - Previews

#Preview("WBToast · success") {
    ZStack(alignment: .bottom) {
        Color.wbPaper.ignoresSafeArea()
        WBToast(content: WBToastContent(
            message: "Thanks — we'll look into it.",
            variant: .success
        ))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.lg)
    }
}

#Preview("WBToast · error") {
    ZStack(alignment: .bottom) {
        Color.wbPaper.ignoresSafeArea()
        WBToast(content: WBToastContent(
            message: "We couldn't send your request. Please try again.",
            variant: .error
        ))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.lg)
    }
}

#Preview("WBToast · with Undo") {
    ZStack(alignment: .bottom) {
        Color.wbPaper.ignoresSafeArea()
        WBToast(content: WBToastContent(
            message: "Low Satellites wristband removed",
            variant: .undo,
            actionTitle: "Undo",
            action: {}
        ))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.lg)
    }
}

#Preview("WBToast · with Undo, AX5") {
    ZStack(alignment: .bottom) {
        Color.wbPaper.ignoresSafeArea()
        WBToast(content: WBToastContent(
            message: "Folk Fest · Day 2 wristband removed",
            variant: .undo,
            actionTitle: "Undo",
            action: {}
        ))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.lg)
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("WBToast · AX5") {
    ZStack(alignment: .bottom) {
        Color.wbPaper.ignoresSafeArea()
        WBToast(content: WBToastContent(
            message: "We couldn't send your request. Please try again.",
            variant: .error
        ))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.lg)
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("WBToast · Reduce Motion") {
    @Previewable @State var toast: WBToastContent? = WBToastContent(
        message: "Thanks — we'll look into it.",
        variant: .success
    )

    ZStack {
        Color.wbPaper.ignoresSafeArea()
        VStack {
            Spacer()
            Button("Show toast") {
                toast = WBToastContent(
                    message: "Thanks — we'll look into it.",
                    variant: .success
                )
            }
            .buttonStyle(.wbInk)
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.xxl)
        }
    }
    .wbToast($toast)
    .environment(\.wbReduceMotion, true)
}
