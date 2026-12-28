//
//  AddShowSheet.swift
//  wristband
//
//  "Can't find your show?" in the search sheet: add the night yourself, then log it.
//

import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.wristband.wristband", category: "AddShow")

@MainActor
@Observable
final class AddShowViewModel {

    var name: String
    var venue = ""
    var city = ""
    var date = Date.now
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    private let adder: any ShowAdder
    private let timeZone: TimeZone

    init(name: String, adder: (any ShowAdder)? = nil, timeZone: TimeZone = .current) {
        self.name = name
        self.adder = adder ?? SupabaseShowAdder(client: SupabaseClientProvider.shared)
        self.timeZone = timeZone
    }

    /// Same limits as `add_show`.
    var canAdd: Bool {
        !isSaving && (1...100).contains(trimmed(name).count) && (1...200).contains(trimmed(venue).count)
            && (1...120).contains(trimmed(city).count)
    }

    func add() async -> Event? {
        guard canAdd else { return nil }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        // The day on the picker, not the same instant in UTC.
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        do {
            return try await adder.add(NewShow(name: trimmed(name), venue: trimmed(venue), city: trimmed(city), day: day))
        } catch ShowAdderError.objectionable {
            errorMessage = "Some of those words aren't allowed. Change them and try again."
        } catch ShowAdderError.dailyLimit {
            errorMessage = "You've added a lot of shows today. Try again tomorrow."
        } catch {
            logger.error("add_show failed: \(error)")
            errorMessage = "We couldn't add your show. Please try again."
        }
        return nil
    }

    private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct AddShowSheet: View {

    @State private var viewModel: AddShowViewModel
    let onAdded: (Event) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?
    private enum Field { case name, venue, city }

    init(viewModel: AddShowViewModel, onAdded: @escaping (Event) -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onAdded = onAdded
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text("Add your show")
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)

                field("Artist or show", text: $viewModel.name, focus: .name, next: .venue)
                field("Venue", text: $viewModel.venue, focus: .venue, next: .city)
                field("City", text: $viewModel.city, focus: .city, next: nil)

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Date")
                        .wbType(.pillLabel)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityHidden(true)
                    DatePicker("Date", selection: $viewModel.date, in: ...Date.now, displayedComponents: .date)
                        .labelsHidden()
                        .tint(Color.wbInk)
                        .frame(minHeight: Spacing.touchTarget)
                }

                Text("Everyone on Wristband can find shows you add, but not who added them.")
                    .wbType(.meta)
                    .foregroundStyle(Color.wbSecondary)

                if let message = viewModel.errorMessage { AuthErrorLine(message: message) }

                Button {
                    Task {
                        guard let event = await viewModel.add() else { return }
                        onAdded(event)
                        dismiss()
                    }
                } label: {
                    if viewModel.isSaving {
                        HStack(spacing: Spacing.sm) {
                            ProgressView().tint(.wbSecondary)
                            Text("Adding…")
                        }
                    } else {
                        Text("Add show")
                    }
                }
                .buttonStyle(.wbInk)
                .disabled(!viewModel.canAdd)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.wbPaper)
        .interactiveDismissDisabled(viewModel.isSaving)
        .presentationDragIndicator(.visible)
        .onAppear { focus = viewModel.name.isEmpty ? .name : .venue }
    }

    private func field(_ label: String, text: Binding<String>, focus field: Field, next: Field?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(label)
                .wbType(.pillLabel)
                .foregroundStyle(Color.wbInk)
                .accessibilityHidden(true)
            TextField("", text: text)
                .wbType(.fieldInput)
                .foregroundStyle(Color.wbInk)
                .textInputAutocapitalization(.words)
                .focused($focus, equals: field)
                .submitLabel(next == nil ? .done : .next)
                .onSubmit { focus = next }
                .accessibilityLabel(label)
                .wbFieldBox(outline: focus == field ? .wbInk : .clear)
        }
    }
}

#if DEBUG
struct PreviewShowAdder: ShowAdder {
    var error: ShowAdderError?
    func add(_ show: NewShow) async throws -> Event {
        if let error { throw error }
        return .placeholder(name: show.name, venueName: show.venue)
    }
}

#Preview("Add show") {
    AddShowSheet(viewModel: AddShowViewModel(name: "Rod Stewart", adder: PreviewShowAdder())) { _ in }
}

#Preview("Add show · error") {
    let viewModel = AddShowViewModel(name: "Rod Stewart", adder: PreviewShowAdder(error: .dailyLimit))
    viewModel.venue = "Rexall Place"
    viewModel.city = "Edmonton"
    return AddShowSheet(viewModel: viewModel) { _ in }.task { _ = await viewModel.add() }
}

#Preview("Add show · AX5") {
    AddShowSheet(viewModel: AddShowViewModel(name: "Rod Stewart", adder: PreviewShowAdder())) { _ in }
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
