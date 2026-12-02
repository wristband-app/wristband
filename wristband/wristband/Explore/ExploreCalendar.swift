//
//  ExploreCalendar.swift
//  wristband
//
//  "Add to calendar" for Explore detail (issue #156). Presents the system event editor, which runs
//  out of process on iOS 17+ and needs no calendar permission; the user's Add or Cancel decides.
//

import EventKit
import EventKitUI
import SwiftUI

// MARK: - Builder

enum ExploreCalendarDraft {

    /// An unsaved calendar event filled from the Explore event. `EKEvent` isn't Sendable: main actor only.
    static func makeEvent(for event: ExploreEvent, in store: EKEventStore) -> EKEvent {
        let draft = EKEvent(eventStore: store)
        draft.title = event.name
        draft.startDate = event.startsAt
        draft.endDate = event.calendarEndDate
        draft.location = event.calendarLocation
        draft.url = event.ticketURL
        return draft
    }
}

// MARK: - Editor

struct ExploreCalendarEditor: UIViewControllerRepresentable {

    let event: ExploreEvent
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = ExploreCalendarDraft.makeEvent(for: event, in: store)
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        private let dismiss: DismissAction

        init(dismiss: DismissAction) { self.dismiss = dismiss }

        func eventEditViewController(
            _ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction
        ) {
            dismiss()
        }
    }
}
