import SwiftUI
import UIKit

struct StoryViewer: View {
    let story: DiscoverStory
    let onOpenEvent: () -> Void
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared

    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        VStack(spacing: Spacing.sm) {
            controls
            GeometryReader { bounds in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        if !story.photos.isEmpty {
                            TabView(selection: $index) {
                                ForEach(Array(story.photos.enumerated()), id: \.element.id) { offset, photo in
                                    StoryPhoto(path: photo.path, loader: loader)
                                        .tag(offset)
                                }
                            }
                            .tabViewStyle(.page(indexDisplayMode: .never))
                            .frame(height: max(bounds.size.height * 0.75, Spacing.touchTarget * 4))
                            .background(Color.wbFill)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.poster, style: .continuous))
                        }
                        Text(story.event.name)
                            .wbType(.title)
                            .accessibilityAddTraits(.isHeader)
                        Text(story.event.venueName)
                            .wbType(.body)
                            .foregroundStyle(Color.wbSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.lg)
                }
            }
            Button("Open show", action: onOpenEvent)
                .buttonStyle(.wbInk)
                .padding(.horizontal, Spacing.lg)
        }
        .padding(.vertical, Spacing.xs)
        .foregroundStyle(Color.wbInk)
        .background(Color.wbPaper)
        .accessibilityAction(.escape) { dismiss() }
    }

    private var controls: some View {
        HStack(spacing: Spacing.xs) {
            if story.photos.count > 1 {
                Button { index = max(0, index - 1) } label: {
                    Image(systemName: "chevron.backward")
                        .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Previous photo")
                .disabled(index == 0)
                Text("\(index + 1) / \(story.photos.count)")
                    .wbType(.metaStrong)
                    .accessibilityLabel("Photo \(index + 1) of \(story.photos.count)")
                    .accessibilityAddTraits(.updatesFrequently)
                Button { index = min(story.photos.count - 1, index + 1) } label: {
                    Image(systemName: "chevron.forward")
                        .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Next photo")
                .disabled(index >= story.photos.count - 1)
            }
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Close story")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Spacing.sm)
    }
}

private struct StoryPhoto: View {
    let path: String
    let loader: any WristbandPhotoLoading
    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel("Concert photo")
            } else if failed {
                VStack(spacing: Spacing.xs) {
                    Text("Photo unavailable").wbType(.body)
                    Button("Retry") { attempt += 1 }
                        .buttonStyle(WBPillButtonStyle(.fill))
                }
            } else {
                // A step darker than the Fill page it sits on, or the pulse wouldn't show.
                Color.wbGrabber.wbSkeleton("Loading photo")
            }
        }
        .task(id: attempt) {
            failed = false
            do {
                let data = try await loader.data(for: path)
                guard !Task.isCancelled else { return }
                image = UIImage(data: data)
                failed = image == nil
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

#if DEBUG
#Preview("Show story · AX5") {
    let photos = (0..<3).map {
        WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "photo-\($0)", position: $0)
    }
    StoryViewer(story: DiscoverStory(event: FeedFixtures.items()[0].event, photos: photos),
                onOpenEvent: {}, loader: PreviewPhotoLoader())
        .dynamicTypeSize(.accessibility5)
}

#Preview("Story photo unavailable") {
    StoryPhoto(path: "missing", loader: PreviewPhotoLoader(mode: .failing))
}

#Preview("Story photo loading") {
    StoryPhoto(path: "loading", loader: PreviewPhotoLoader(mode: .loading))
}
#endif
