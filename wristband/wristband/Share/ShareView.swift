//
//  ShareView.swift
//  wristband
//
//  B11 Share to story (F8-01). Design: design/v4/screens/V4Share.dc.html.
//  Night full-screen cover opened from Reveal and Wristband detail. Pick a layout, then
//  share (Story / More), copy as a sticker, or save to Photos. Close returns to the opener.
//  Story is the screen's one orange action; it opens the system share sheet for now.
//

import SwiftUI
import Accessibility

struct ShareView: View {

    @State private var vm: ShareViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Tile row height needs the height of the caption and action row below the grid.
    @State private var belowGridHeight: CGFloat = 150
    @State private var gridWidth: CGFloat = 0

    private let gridGap = Spacing.sm
    private let minimumTileHeight: CGFloat = 160

    init(wristband: Wristband) {
        _vm = State(initialValue: ShareViewModel(wristband: wristband))
    }

    /// Preview / test init.
    init(viewModel: ShareViewModel) {
        _vm = State(initialValue: viewModel)
    }

    var body: some View {
        ZStack {
            Color.wbNight.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                GeometryReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            grid(tileHeight: tileHeight(availableHeight: proxy.size.height))
                            belowGrid
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .wbToast($vm.toast)
        .onAppear {
            AccessibilityNotification.Announcement("Share. Wristband layout selected.").post()
        }
        // Dark preference lights the status bar; content stays on the light tokens (Night is fixed).
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.dark)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.wbTitle)
                    .fontWeight(.bold)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .foregroundStyle(Color.white)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("Close")

            Text("Share")
                .wbType(.navTitle)
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, Spacing.sm)
        .frame(minHeight: 44)
    }

    // MARK: - Grid

    /// Two rows share the height left over after the caption and actions; they scroll when it is too small.
    private func tileHeight(availableHeight: CGFloat) -> CGFloat {
        max(minimumTileHeight, (availableHeight - belowGridHeight - Spacing.xs - gridGap) / 2)
    }

    private func grid(tileHeight: CGFloat) -> some View {
        let tileWidth = max(0, (gridWidth - gridGap) / 2)
        return VStack(spacing: gridGap) {
            HStack(spacing: gridGap) {
                tile(.wristband).frame(height: tileHeight)
                tile(.score).frame(height: tileHeight)
            }
            // The third tile sits centred in row 2 at the same width as the others.
            tile(.mini)
                .frame(width: tileWidth, height: tileHeight)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xs)
        .onGeometryChange(for: CGFloat.self) { $0.size.width - 2 * Spacing.lg } action: { gridWidth = $0 }
        .wbAnimation(Motion.standard, value: vm.selected)
    }

    private func tile(_ layout: ShareLayout) -> some View {
        ShareLayoutTile(layout: layout, wristband: vm.wristband, isSelected: vm.selected == layout) {
            vm.select(layout)
        }
    }

    // MARK: - Caption and actions

    private var belowGrid: some View {
        VStack(spacing: 0) {
            Text("Transparent background. Drop it over your own photo or video.")
                .wbType(.finePrint)
                .foregroundStyle(Color.wbNightSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, Spacing.sm)
                .padding(.horizontal, Spacing.lg)
            actionRow
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { belowGridHeight = $0 }
    }

    private var actionRow: some View {
        // Accessibility sizes: full-width leading rows so labels never break mid-word.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.xxs))
        return layout {
            shareAction(title: "Story", systemImage: "camera", isPrimary: true,
                        accessibilityLabel: "Share to your story")
            action(title: "Copy sticker", systemImage: "doc.on.doc", accessibilityLabel: "Copy sticker") {
                vm.copySticker()
            }
            action(title: "Save", systemImage: "arrow.down.to.line", accessibilityLabel: "Save to Photos") {
                Task { await vm.save() }
            }
            shareAction(title: "More", systemImage: "square.and.arrow.up", isPrimary: false,
                        accessibilityLabel: "More sharing options")
        }
        .padding(.top, 14) // V4Share: padding 14px 12px 34px (bottom is the safe area plus this gap)
        .padding(.horizontal, Spacing.sm)
        .padding(.bottom, Spacing.xs)
    }

    /// Story and More: the system share sheet with the rendered PNG. Disabled until an image exists.
    @ViewBuilder
    private func shareAction(title: String, systemImage: String, isPrimary: Bool, accessibilityLabel: String) -> some View {
        if let image = vm.image {
            ShareLink(
                item: image,
                preview: SharePreview("\(vm.wristband.eventName) wristband", image: Image(uiImage: image.uiImage))
            ) {
                ShareActionLabel(title: title, systemImage: systemImage, isPrimary: isPrimary, isEnabled: true)
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint("Opens the share sheet")
        } else {
            Button {} label: {
                ShareActionLabel(title: title, systemImage: systemImage, isPrimary: isPrimary, isEnabled: false)
            }
            .buttonStyle(.wbPress)
            .disabled(true)
            .accessibilityLabel(accessibilityLabel)
        }
    }

    private func action(title: String, systemImage: String, accessibilityLabel: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            ShareActionLabel(title: title, systemImage: systemImage, isPrimary: false, isEnabled: vm.image != nil)
        }
        .buttonStyle(.wbPress)
        .disabled(vm.image == nil)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - ShareActionLabel

/// A `circleDiameter` circle with a symbol and a label below. Disabled = tile fill + secondary text.
private struct ShareActionLabel: View {
    let title: String
    let systemImage: String
    let isPrimary: Bool
    let isEnabled: Bool

    private static let circleDiameter: CGFloat = 56 // V4Share action circle: 56px
    private static let labelGap: CGFloat = 6        // V4Share: circle to label 6px

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: Spacing.md))
            : AnyLayout(VStackLayout(spacing: Self.labelGap))
        return layout {
            Circle()
                .fill(isPrimary && isEnabled ? Color.wbOrange : Color.wbNightTile)
                .frame(width: Self.circleDiameter, height: Self.circleDiameter)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.wbTitle)
                        .dynamicTypeSize(.large)
                        .foregroundStyle(isEnabled ? Color.white : Color.wbNightSecondary)
                }
            Text(title)
                .wbType(.shareAction)
                .foregroundStyle(isEnabled ? Color.white : Color.wbNightSecondary)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .center)
                .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Previews

private let previewDate = Calendar(identifier: .gregorian)
    .date(from: DateComponents(year: 2026, month: 11, day: 7))!
private let previewBand = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: previewDate, score: 9, serial: 24)
private let previewNoSerialBand = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: previewDate, score: 9, serial: nil)
private let previewLongBand = Wristband(
    eventName: "An Incredibly Long Event Name That Wraps", venueName: "The Incredible Very Long Venue Name Hall",
    date: previewDate, score: 10, serial: nil)

private struct PreviewSaver: PhotoSaving {
    func savePNG(_ data: Data) async throws {}
}

private func previewModel(_ wristband: Wristband, selected: ShareLayout = .wristband) -> ShareViewModel {
    let model = ShareViewModel(wristband: wristband, photoSaver: PreviewSaver())
    model.select(selected)
    return model
}

#Preview("Share · wristband selected") {
    ShareView(viewModel: previewModel(previewBand))
}

#Preview("Share · score selected") {
    ShareView(viewModel: previewModel(previewBand, selected: .score))
}

#Preview("Share · mini selected") {
    ShareView(viewModel: previewModel(previewBand, selected: .mini))
}

#Preview("Share · long event name") {
    ShareView(viewModel: previewModel(previewLongBand, selected: .score))
}

#Preview("Share · no serial (Reveal path)") {
    ShareView(viewModel: previewModel(previewNoSerialBand))
}

#Preview("Share · AX5, wristband selected") {
    ShareView(viewModel: previewModel(previewBand))
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Share · AX5, mini selected") {
    ShareView(viewModel: previewModel(previewBand, selected: .mini))
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Share · Reduce Motion") {
    ShareView(viewModel: previewModel(previewBand))
        .environment(\.wbReduceMotion, true)
}
