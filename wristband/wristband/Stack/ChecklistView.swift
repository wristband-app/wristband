//
//  ChecklistView.swift
//  wristband
//
//  "Start your stack" on the Stack tab. Design: docs/design/explore/GettingStarted.html.
//

import SwiftUI

struct ChecklistView: View {

    let model: ChecklistViewModel
    let wristbands: [ProfileWristband]
    let onAction: (ChecklistStep) -> Void
    let onRemind: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var markSize: CGFloat = Spacing.stepMark

    var body: some View {
        let steps = model.steps(wristbands)
        let current = steps.first { !model.isDone($0, wristbands) }
        VStack(alignment: .leading, spacing: 0) {
            header(done: steps.count { model.isDone($0, wristbands) }, total: steps.count)
            ForEach(Array(steps.enumerated()), id: \.element) { index, step in
                if index > 0 { Rectangle().fill(Color.wbHairline).frame(height: 1) }
                row(step, number: index + 1, isCurrent: step == current)
            }
        }
    }

    private func header(done: Int, total: Int) -> some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Start your stack")
                    .wbType(.title)
                    .foregroundStyle(Color.wbInk)
                Text("\(done) of \(total) done")
                    .wbType(.caption)
                    .foregroundStyle(Color.wbSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Button("Hide") { model.end() }
                .buttonStyle(.wbTextInk)
                .accessibilityHint("Removes these steps from your stack")
        }
    }

    // MARK: Row

    private func row(_ step: ChecklistStep, number: Int, isCurrent: Bool) -> some View {
        let isDone = model.isDone(step, wristbands)
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            layout {
                mark(number, isDone: isDone, isCurrent: isCurrent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title(step))
                        .wbType(.headline)
                        .foregroundStyle(isDone ? Color.wbSecondary : Color.wbInk)
                    Text(detail(step, isDone: isDone))
                        .wbType(.caption)
                        .foregroundStyle(Color.wbSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityValue(isDone ? "Done" : "Step \(number)")
                if !isDone { button(step, isCurrent: isCurrent) }
            }
            if step == .look, !isDone, let shows = model.available(wristbands) {
                HStack(spacing: -Spacing.xs) {
                    ForEach(shows) { WristbandThumbnail(style: model.isOpen ? BandStyle(eventID: $0.id) : nil) }
                }
                .padding(.leading, isLarge ? 0 : markSize)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.sm)
    }

    private func mark(_ number: Int, isDone: Bool, isCurrent: Bool) -> some View {
        ZStack {
            if isDone {
                Circle().fill(Color.wbInk)
                Image(systemName: "checkmark").foregroundStyle(Color.wbPaper)
            } else {
                Circle().strokeBorder(isCurrent ? Color.wbInk : Color.wbHairline, lineWidth: StrokeWidth.stepMark)
                Text(number, format: .number).foregroundStyle(isCurrent ? Color.wbInk : Color.wbSecondary)
            }
        }
        .wbType(.pillLabel)
        .frame(width: markSize, height: markSize)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func button(_ step: ChecklistStep, isCurrent: Bool) -> some View {
        let style = WBPillButtonStyle(isCurrent ? .ink : .fill)
        switch step {
        case .collect:
            Button("Log") { onAction(step) }.buttonStyle(style)
                .accessibilityHint("Opens search")
        case .rate:
            if !wristbands.isEmpty {
                Button("Rate") { onAction(step) }.buttonStyle(style)
                    .accessibilityHint("Opens your newest unrated wristband")
            }
        case .plan:
            Button("Explore") { onAction(step) }.buttonStyle(style)
                .accessibilityHint("Opens upcoming shows")
        case .look:
            if model.isOpen {
                if model.available(wristbands) != nil {
                    Button("Look") { onAction(step) }.buttonStyle(style)
                }
            } else if model.checklist?.isReminderSet != true {
                Button("Remind me", action: onRemind).buttonStyle(WBPillButtonStyle())
                    .accessibilityHint("Sends one notification tomorrow at 6 PM")
            }
        }
    }

    // MARK: Copy

    private func title(_ step: ChecklistStep) -> String {
        switch step {
        case .collect: "Collect a wristband"
        case .rate: "Rate one of them"
        case .plan: "Say you're going to a show"
        case .look:
            switch model.available(wristbands)?.count {
            case nil, 0: "Look through more shows"
            case 1: "Look at 1 more show"
            case let count?: "Look through \(count) more shows"
            }
        }
    }

    private func detail(_ step: ChecklistStep, isDone: Bool) -> String {
        switch step {
        case .collect:
            return isDone ? "\(wristbands.count) in your stack" : "Start with the last show you went to."
        case .rate:
            if let rated = wristbands.first(where: { $0.score != nil }), let score = rated.score {
                return "\(rated.event.name), \(score)"
            }
            return "Scores put your shows in order."
        case .plan:
            return "We'll ask if you made it."
        case .look:
            if isDone { return "All looked through." }
            if !model.isOpen {
                return model.checklist?.isReminderSet == true
                    ? "Ready tomorrow. We'll remind you at 6 PM." : "Ready tomorrow."
            }
            return model.showsFailed && model.available(wristbands) == nil
                ? "We couldn't load them. Pull down to try again." : "Were you at any of them?"
        }
    }
}

// MARK: - Previews

#if DEBUG
extension ChecklistViewModel {
    /// `day` 1 is the day onboarding finished; the last step opens on day 2.
    static func preview(day: Int = 1, hasPlans: Bool = false, isReminderSet: Bool = false, fails: Bool = false) -> ChecklistViewModel {
        let store = ChecklistStore(defaults: UserDefaults(suiteName: "checklist-preview-\(UUID().uuidString)") ?? .standard)
        let started = Date.now.addingTimeInterval(-Double(day - 1) * 86_400)
        store.save(Checklist(startedAt: started, offered: [], hasPlans: hasPlans, isReminderSet: isReminderSet),
                   for: ProfileFixtures.header.userID)
        let events = (1...5).map {
            Event(id: UUID(), name: "Show \($0)", venueName: "Midway", venueCity: "Edmonton",
                  startsAt: .now.addingTimeInterval(-Double($0) * 86_400), year: 2026, source: "seed", sourceId: "\($0)")
        }
        return ChecklistViewModel(reader: PreviewReadyEventsReader(events: events, fails: fails), store: store,
                                  schedule: { _ in true }, cancel: {})
    }
}

private struct ChecklistPreview: View {
    @State var model: ChecklistViewModel
    var wristbands = ProfileFixtures.wristbands()

    var body: some View {
        ScrollView {
            if model.checklist != nil {
                ChecklistView(model: model, wristbands: wristbands, onAction: { _ in }, onRemind: {})
                    .padding(Spacing.lg)
            }
        }
        .task { await model.load(for: ProfileFixtures.header.userID, wristbands: wristbands) }
    }
}

#Preview("Checklist · nothing collected") { ChecklistPreview(model: .preview(), wristbands: []) }
#Preview("Checklist · day 1") { ChecklistPreview(model: .preview(hasPlans: true, isReminderSet: true)) }
#Preview("Checklist · day 2") { ChecklistPreview(model: .preview(day: 2, hasPlans: true)) }
#Preview("Checklist · day 2, offline") { ChecklistPreview(model: .preview(day: 2, fails: true)) }
#Preview("Checklist · AX5") { ChecklistPreview(model: .preview(day: 2)).environment(\.dynamicTypeSize, .accessibility5) }
#endif
