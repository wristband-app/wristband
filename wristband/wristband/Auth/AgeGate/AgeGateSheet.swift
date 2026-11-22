//
//  AgeGateSheet.swift
//  wristband
//
//  "When's your birthday?" right after sign-in (AgeCheckView). See AgeGate.swift for the rules.
//

import SwiftUI

struct AgeGateSheet: View {

    let onConfirm: (Date) -> Void

    @State private var birthday = Date.now
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("When's your birthday?")
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.lg)

                Text("Wristband is for people \(LegalLinks.minimumAge) and older. We only use this to check, and we don't keep your birthday.")
                    .wbType(.introBody)
                    .foregroundStyle(Color.wbInkMuted)
                    .padding(.top, Spacing.sm)

                DatePicker("Birthday", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.md)

                Button("Continue") {
                    onConfirm(birthday)
                    dismiss()
                }
                .buttonStyle(.wbInk)
                .padding(.top, Spacing.lg)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.wbPaper)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview("Age gate") {
    Color.wbPaper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
        AgeGateSheet { _ in }
    }
}

#Preview("Age gate — AX5") {
    Color.wbPaper.ignoresSafeArea().sheet(isPresented: .constant(true)) {
        AgeGateSheet { _ in }.environment(\.dynamicTypeSize, .accessibility5)
    }
}
