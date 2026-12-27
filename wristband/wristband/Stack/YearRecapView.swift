//
//  YearRecapView.swift
//  wristband
//
//  "Eight nights out.": a ring for every month you went out, then the year's best bits.
//  Design: design/v8/Recap.dc.html. The page doubles as the shared 1080×1920 image.
//

import SwiftUI

struct YearRecapView: View {

    let recap: YearRecap

    @Environment(\.dismiss) private var dismiss
    @State private var image: SharedStoryImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(String(recap.year)).wbType(.groupTitle).foregroundStyle(Color.wbNightSecondary)
                Spacer()
                WBCircleButton("Close", systemImage: "xmark", background: .white) { dismiss() }
            }
            .padding([.horizontal, .top], Spacing.lg)
            ViewThatFits(in: .vertical) {
                YearRecapPage(recap: recap)
                ScrollView { YearRecapPage(recap: recap) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            share.padding(Spacing.lg)
        }
        .background(Color.wbInk.ignoresSafeArea())
        .task { image = YearRecapPage.export(recap) }
    }

    @ViewBuilder
    private var share: some View {
        if let image {
            ShareLink(item: image, preview: SharePreview("My \(String(recap.year))", image: Image(uiImage: image.uiImage))) {
                Label("Share my year", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.wbWhite)
        } else {
            Button("Share my year", systemImage: "square.and.arrow.up") {}.buttonStyle(.wbWhite).disabled(true)
        }
    }
}

struct YearRecapPage: View {

    let recap: YearRecap
    /// The still image: no entrance, and the wordmark at the foot.
    var isExport = false

    private static let exportSize = CGSize(width: 405, height: 720)
    private static let exportScale: CGFloat = 1080 / 405

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hasAppeared = false

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    private var isShown: Bool { hasAppeared || isExport }

    static func export(_ recap: YearRecap) -> SharedStoryImage? {
        ShareRenderer.render(
            YearRecapPage(recap: recap, isExport: true).environment(\.dynamicTypeSize, .large),
            size: exportSize, scale: exportScale, name: "my \(recap.year)"
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            Text(recap.title)
                .wbType(.display)
                .foregroundStyle(Color.wbPaper)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            months
            facts
            if isExport {
                Spacer(minLength: 0)
                Text("wristband")
                    .font(.wbWordmark(size: 28, relativeTo: .title))
                    .foregroundStyle(Color.wbPaper)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(isExport ? Spacing.xxl : Spacing.lg)
        .frame(width: isExport ? Self.exportSize.width : nil, height: isExport ? Self.exportSize.height : nil)
        .background(Color.wbInk)
        .onAppear { hasAppeared = true }
    }

    private var months: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs),
                            count: dynamicTypeSize.isAccessibilitySize ? 3 : 4)
        return LazyVGrid(columns: columns, spacing: Spacing.sm) {
            ForEach(Array(recap.months.enumerated()), id: \.offset) { index, style in
                VStack(spacing: 0) {
                    ring(style)
                    Text(Self.monthNames[index])
                        .wbType(.metaStrong)
                        .foregroundStyle(style == nil ? Color.wbNightSecondary : .wbPaper)
                }
                .scaleEffect(isShown || reduceMotion ? 1 : 0.3)
                .opacity(isShown ? 1 : 0)
                .animation(isExport ? nil : Motion.resolved(Motion.arrival, reduceMotion: reduceMotion)
                    .delay(reduceMotion ? 0 : 0.15 + Double(index) * 0.05), value: hasAppeared)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Shows in \(recap.months.compactMap { $0 }.count) of 12 months")
    }

    @ViewBuilder
    private func ring(_ style: BandStyle?) -> some View {
        if let style {
            WristbandThumbnail(style: style, size: 72, pageColor: .wbInk)
        } else {
            Ellipse()
                .stroke(Color.wbPaper.opacity(0.2), lineWidth: 3)
                .frame(width: 52, height: 29)
                .rotationEffect(.degrees(-10))
                .frame(width: 72, height: 72)
        }
    }

    private var facts: some View {
        VStack(spacing: 0) {
            ForEach(recap.facts) { fact in
                Color.wbPaper.opacity(0.2).frame(height: 1)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                    Text(fact.label).foregroundStyle(Color.wbNightSecondary)
                    Spacer(minLength: 0)
                    Text(fact.value).foregroundStyle(Color.wbPaper).multilineTextAlignment(.trailing)
                }
                .wbType(.headline)
                .padding(.vertical, Spacing.sm)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private static let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
}

#if DEBUG
private let previewRecap = YearRecap(
    ProfileFixtures.wristbands(), now: ISO8601DateFormatter().date(from: "2026-12-01T00:00:00Z")!,
    calendar: Calendar(identifier: .gregorian))!

#Preview("Recap") { YearRecapView(recap: previewRecap) }
#Preview("Recap · shared image") { YearRecapPage(recap: previewRecap, isExport: true) }
#Preview("Recap · Reduce Motion") { YearRecapView(recap: previewRecap).environment(\.wbReduceMotion, true) }
#Preview("Recap · AX5") { YearRecapView(recap: previewRecap).environment(\.dynamicTypeSize, .accessibility5) }
#endif
