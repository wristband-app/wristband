import SwiftUI

struct StoryRow: View {
    let stories: [DiscoverStory]
    let onSelect: (DiscoverStory) -> Void
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    @State private var isDrawn = false

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    private let diameter = Spacing.xxl * 2

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.sm) {
                    ForEach(Array(stories.enumerated()), id: \.element.id) { index, story in
                        if let cover = story.photos.first {
                            Button { onSelect(story) } label: {
                                VStack(spacing: Spacing.xs) {
                                    WristbandPhotoTile(path: cover.path, loader: loader)
                                        .frame(width: diameter, height: diameter)
                                        .clipShape(Circle())
                                        .padding(6)
                                        .overlay {
                                            // Each ring draws itself round, one after the other.
                                            Circle()
                                                .inset(by: StrokeWidth.storyRing / 2)
                                                .trim(from: 0, to: isDrawn ? 1 : 0)
                                                .stroke(BandStyle(eventID: story.event.id).color,
                                                        style: StrokeStyle(lineWidth: StrokeWidth.storyRing, lineCap: .round))
                                                .rotationEffect(.degrees(-90))
                                                .animation(
                                                    Motion.resolved(.easeOut(duration: 0.6), reduceMotion: reduceMotion)
                                                        .delay(reduceMotion ? 0 : Double(min(index, 6)) * 0.08),
                                                    value: isDrawn
                                                )
                                        }
                                    Text(story.event.artistName ?? story.event.name)
                                        .wbType(.metaStrong)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(width: typeSize.isAccessibilitySize ? diameter * 3 : diameter + Spacing.lg)
                            }
                            .buttonStyle(.wbPress)
                            .accessibilityLabel("\(story.event.name) at \(story.event.venueName)")
                            .accessibilityHint("Opens concert photos")
                        }
                    }
                }
                .padding(.horizontal, Spacing.lg)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.wbInk)
        .padding(.vertical, Spacing.md)
        .onAppear { isDrawn = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Recent show photos")
    }
}

#if DEBUG
#Preview("Discover stories") {
    let stories = FeedFixtures.items().map { item in
        DiscoverStory(event: item.event, photos: [
            WristbandPhoto(id: UUID(), wristbandID: item.id, path: "preview", position: 0)
        ])
    }
    StoryRow(stories: stories, onSelect: { _ in }, loader: PreviewPhotoLoader())
}
#endif
