//
//  TokenCatalogView.swift
//  wristband
//
//  Developer-facing token catalog. Renders all colour, spacing and radius tokens
//  so they can be eyeballed after a simulator run. This view is temporary
//  scaffolding; ContentView will be replaced in F0-06 with the real app shell.
//
//  Note: typography tokens (F0-02) do not exist yet. Labels use system fonts
//  (.caption, .body) which is acceptable inside Shared/Design/.
//

import SwiftUI

struct TokenCatalogView: View {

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
    private let swatchColumns = [
        GridItem(.adaptive(minimum: 80), spacing: Spacing.sm),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xxl) {
                colourSection
                spacingSection
                radiusSection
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
            HStack(alignment: .bottom, spacing: Spacing.md) {
                ForEach(spacings) { entry in
                    spacingBar(entry)
                }
            }
        }
    }

    private var radiusSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            catalogSectionHeader("Radius")
            HStack(alignment: .top, spacing: Spacing.md) {
                ForEach(radii) { entry in
                    radiusTile(entry)
                }
            }
        }
    }

    // MARK: - Components

    private func catalogSectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.headline)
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
                .font(.caption2)
                .foregroundStyle(Color.wbInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func spacingBar(_ entry: SpacingEntry) -> some View {
        VStack(spacing: Spacing.xxs) {
            Rectangle()
                .fill(Color.wbOrange)
                .frame(width: entry.value, height: entry.value)
            Text(entry.swiftName)
                .font(.caption2)
                .foregroundStyle(Color.wbInk)
            Text("\(Int(entry.value))pt")
                .font(.caption2)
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
                .font(.caption2)
                .foregroundStyle(Color.wbInk)
            Text("\(Int(entry.value))pt")
                .font(.caption2)
                .foregroundStyle(Color.wbSecondary)
        }
    }
}

// MARK: - Preview

#Preview {
    TokenCatalogView()
}
