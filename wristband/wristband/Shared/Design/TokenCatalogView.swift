//
//  TokenCatalogView.swift
//  wristband
//
//  Developer-facing token catalog. Renders all colour, spacing, radius and
//  typography tokens so they can be eyeballed after a simulator run.
//  This view is temporary scaffolding; ContentView will be replaced in F0-06
//  with the real app shell.
//

import SwiftUI

struct TokenCatalogView: View {

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Data

    private struct ColourEntry: Identifiable {
        let id = UUID()
        let swiftName: String
        let color: Color
    }

    private struct SpacingEntry: Identifiable {
        let id = UUID()
        let swiftName: String
        let value: CGFloat
    }

    private struct RadiusEntry: Identifiable {
        let id = UUID()
        let swiftName: String
        let value: CGFloat
    }

    private let colours: [ColourEntry] = [
        ColourEntry(swiftName: ".wbOrange",     color: .wbOrange),
        ColourEntry(swiftName: ".wbBandOrange", color: .wbBandOrange),
        ColourEntry(swiftName: ".wbInk",        color: .wbInk),
        ColourEntry(swiftName: ".wbPaper",      color: .wbPaper),
        ColourEntry(swiftName: ".wbFill",       color: .wbFill),
        ColourEntry(swiftName: ".wbHairline",   color: .wbHairline),
        ColourEntry(swiftName: ".wbSecondary",  color: .wbSecondary),
        ColourEntry(swiftName: ".wbOrangeText", color: .wbOrangeText),
        ColourEntry(swiftName: ".wbDanger",     color: .wbDanger),
        ColourEntry(swiftName: ".wbNight",      color: .wbNight),
    ]

    private let spacings: [SpacingEntry] = [
        SpacingEntry(swiftName: "xxs",  value: Spacing.xxs),
        SpacingEntry(swiftName: "xs",   value: Spacing.xs),
        SpacingEntry(swiftName: "sm",   value: Spacing.sm),
        SpacingEntry(swiftName: "md",   value: Spacing.md),
        SpacingEntry(swiftName: "lg",   value: Spacing.lg),
        SpacingEntry(swiftName: "xl",   value: Spacing.xl),
        SpacingEntry(swiftName: "xxl",  value: Spacing.xxl),
    ]

    private let radii: [RadiusEntry] = [
        RadiusEntry(swiftName: "row",    value: Radius.row),
        RadiusEntry(swiftName: "field",  value: Radius.field),
        RadiusEntry(swiftName: "hero",   value: Radius.hero),
        RadiusEntry(swiftName: "poster", value: Radius.poster),
        RadiusEntry(swiftName: "sheet",  value: Radius.sheet),
    ]

    // MARK: - Layout

    private let swatchSize: CGFloat = 56
    private var swatchColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            [GridItem(.flexible(), spacing: Spacing.sm)]
        } else {
            [GridItem(.adaptive(minimum: 80), spacing: Spacing.sm)]
        }
    }

    private var specimenLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
        } else {
            AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.md))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                colourSection
                spacingSection
                radiusSection
                typographySection
            }
            .padding(Spacing.lg)
        }
        .background(Color.wbPaper)
    }

    // MARK: - Sections

    private var colourSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Colours")
            LazyVGrid(columns: swatchColumns, alignment: .leading, spacing: Spacing.md) {
                ForEach(colours) { entry in
                    colourSwatch(entry)
                }
            }
        }
    }

    private var spacingSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Spacing")
            specimenLayout {
                ForEach(spacings) { entry in
                    spacingBar(entry)
                }
            }
        }
    }

    private var radiusSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Radius")
            specimenLayout {
                ForEach(radii) { entry in
                    radiusTile(entry)
                }
            }
        }
    }

    private var typographySection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Typography")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(WBType.allCases, id: \.self) { token in
                    typographyRow(token)
                    Rectangle()
                        .fill(Color.wbHairline)
                        .frame(height: 1)
                }
                wordmarkRow
            }
        }
    }

    // MARK: - Components

    private func catalogSectionHeader(_ title: String) -> some View {
        Text(title)
            .wbType(.title)
            .foregroundStyle(Color.wbInk)
    }

    private func colourSwatch(_ entry: ColourEntry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .fill(entry.color)
                .frame(width: swatchSize, height: swatchSize)
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                        .strokeBorder(Color.wbHairline, lineWidth: 1)
                )
                .accessibilityLabel(entry.swiftName)
            Text(entry.swiftName)
                .wbType(.caption)
                .foregroundStyle(Color.wbInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func spacingBar(_ entry: SpacingEntry) -> some View {
        VStack(spacing: Spacing.xxs) {
            Rectangle()
                .fill(Color.wbOrange)
                .frame(width: entry.value, height: entry.value)
            Text(entry.swiftName)
                .wbType(.caption)
                .foregroundStyle(Color.wbInk)
            Text("\(Int(entry.value))pt")
                .wbType(.overline)
                .foregroundStyle(Color.wbSecondary)
        }
    }

    private func radiusTile(_ entry: RadiusEntry) -> some View {
        VStack(spacing: Spacing.xxs) {
            RoundedRectangle(cornerRadius: entry.value, style: .continuous)
                .fill(Color.wbFill)
                .frame(width: 56, height: 56)
                .overlay(
                    RoundedRectangle(cornerRadius: entry.value, style: .continuous)
                        .strokeBorder(Color.wbHairline, lineWidth: 1)
                )
                .accessibilityLabel("Radius \(entry.swiftName), \(Int(entry.value)) points")
            Text(entry.swiftName)
                .wbType(.caption)
                .foregroundStyle(Color.wbInk)
            Text("\(Int(entry.value))pt")
                .wbType(.overline)
                .foregroundStyle(Color.wbSecondary)
        }
    }

    @ViewBuilder
    private func catalogSpecimen<Metadata: View, Sample: View>(
        @ViewBuilder metadata: () -> Metadata,
        @ViewBuilder sample: () -> Sample
    ) -> some View {
        let stacked = VStack(alignment: .leading, spacing: Spacing.sm) {
            metadata()
            sample().fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if dynamicTypeSize.isAccessibilitySize {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Spacing.md) {
                    metadata().frame(width: 140, alignment: .leading)
                    Spacer(minLength: 0)
                    sample().fixedSize()
                }
                stacked
            }
        }
    }

    private func typographyRow(_ token: WBType) -> some View {
        catalogSpecimen {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(token.swiftName)
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(nil)
                Text(token.catalogMeta)
                    .wbType(.overline)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(nil)
            }
        } sample: {
            Text(token.sampleText)
                .wbType(token)
                .foregroundStyle(Color.wbInk)
                .lineLimit(nil)
                .accessibilityLabel(
                    "\(token.accessibilityName), Plus Jakarta Sans \(token.weightName), \(Int(token.size)) point"
                )
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }

    private var wordmarkRow: some View {
        catalogSpecimen {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(".wbWordmark")
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(nil)
                Text("40 / — · Regular · —")
                    .wbType(.overline)
                    .foregroundStyle(Color.wbSecondary)
                    .lineLimit(nil)
            }
        } sample: {
            Text("wristband")
                .font(Font.wbWordmark(size: 40))
                .foregroundStyle(Color.wbInk)
                .lineLimit(nil)
                .accessibilityLabel("Wordmark, Bagel Fat One Regular, 40 point")
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Preview

#Preview("Token catalog") {
    TokenCatalogView()
}

#Preview("Token catalog · AX5") {
    TokenCatalogView()
        .environment(\.dynamicTypeSize, .accessibility5)
}
