//
//  ShareView.swift
//  wristband
//
//  Share to story. Design: design/v8/Share.dc.html. Full-screen cover opened from Reveal and
//  Wristband detail: put a Band, Stack or Score sticker on your own photo, then post or save it.
//  "Add to story" opens the system share sheet.
//

import Accessibility
import PhotosUI
import SwiftUI

struct ShareView: View {

    @State private var vm: ShareViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(wristband: Wristband, bands: [WristbandTower.Band] = []) {
        _vm = State(initialValue: ShareViewModel(content: ShareContent(wristband: wristband, bands: bands)))
    }

    /// Preview / test init.
    init(viewModel: ShareViewModel) {
        _vm = State(initialValue: viewModel)
    }

    var body: some View {
        VStack(spacing: Spacing.md) {
            header
            GeometryReader { proxy in
                let canvas = ShareRenderer.canvasSize
                let fit = min(proxy.size.width / canvas.width, proxy.size.height / canvas.height)
                ShareCanvasView(content: vm.content)
                    .clipShape(.rect(cornerRadius: Radius.sheet, style: .continuous))
                    .scaleEffect(fit)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(vm.layout.rawValue) sticker for \(vm.content.wristband.eventName)")
                    .accessibilityAddTraits(.isImage)
            }
            if vm.layouts.count > 1 {
                WBSegmentedControl(
                    selection: $vm.layout.animation(Motion.standard),
                    options: vm.layouts,
                    title: \.rawValue,
                    trackColor: .wbGhostBand,
                    accessibilityLabel: "Sticker"
                )
                // The picker and buttons stop growing before they push the picture off the screen.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            actions.dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.sm)
        .background(Color.wbFill, ignoresSafeAreaEdges: .all)
        .wbToast($vm.toast)
        .sensoryFeedback(.selection, trigger: vm.layout)
        .task(id: vm.pickerItem) { await vm.loadPicked() }
        .onAppear { AccessibilityNotification.Announcement("Share. Band sticker selected.").post() }
    }

    private var header: some View {
        HStack {
            WBCircleButton("Close", systemImage: "xmark", background: .white) { dismiss() }
            Text("Share")
                .wbType(.navTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            PhotosPicker(selection: $vm.pickerItem, matching: .images, preferredItemEncoding: .compatible) {
                WBCircleIcon(systemImage: "camera", background: .white)
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel(vm.content.photo == nil ? "Add your photo" : "Change photo")
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.top, Spacing.xs)
    }

    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            if let image = vm.image {
                ShareLink(
                    item: image,
                    preview: SharePreview("\(image.eventName) wristband", image: Image(uiImage: image.uiImage))
                ) { Text("Add to story") }
                    .buttonStyle(.wbInk)
                    .accessibilityHint("Opens the share sheet")
            } else {
                Button("Add to story") {}.buttonStyle(.wbInk).disabled(true)
            }
            HStack(spacing: Spacing.xs) {
                Button("Save") { Task { await vm.save() } }
                    .buttonStyle(.wbWhite)
                    .disabled(vm.image == nil)
                    .accessibilityLabel("Save to Photos")
                Button("Copy sticker", systemImage: "doc.on.doc") { vm.copySticker() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.wbWhite)
                    .frame(width: 54)
            }
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 160)
        }
    }
}

// MARK: - Previews

#if DEBUG
private struct PreviewSaver: PhotoSaving {
    func savePNG(_ data: Data) async throws {}
}

private func previewModel(_ layout: ShareLayout) -> ShareViewModel {
    let stack = ProfileFixtures.wristbands()
    return ShareViewModel(
        content: ShareContent(layout: layout, wristband: stack[0].wristband, bands: stack.towerBands),
        photoSaver: PreviewSaver()
    )
}

#Preview("Share · band") { ShareView(viewModel: previewModel(.band)) }
#Preview("Share · stack") { ShareView(viewModel: previewModel(.stack)) }
#Preview("Share · score") { ShareView(viewModel: previewModel(.score)) }
#Preview("Share · AX5") {
    ShareView(viewModel: previewModel(.band)).environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Share · Reduce Motion") {
    ShareView(viewModel: previewModel(.stack)).environment(\.wbReduceMotion, true)
}
#endif
