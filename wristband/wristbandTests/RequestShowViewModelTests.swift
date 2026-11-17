//
//  RequestShowViewModelTests.swift
//  wristbandTests
//
//  Tests for SearchResultsViewModel.requestShow(query:) (F2-04).
//  Uses StubEventRequestWriter from EventRequestWriterTests.swift (same module).
//

import Testing
import Foundation
@testable import wristband

// MARK: - Helpers

@MainActor
private func makeVM(
    writer: StubEventRequestWriter = StubEventRequestWriter()
) -> SearchResultsViewModel {
    let stub = StubEventsReader()
    let store = EventsStore(reader: stub, debounceDuration: .zero)
    return SearchResultsViewModel(
        eventsStore: store,
        eventRequestWriter: writer
    )
}

// MARK: - Suite

@MainActor
@Suite("SearchResultsViewModel.requestShow")
struct RequestShowViewModelTests {

    // MARK: - Happy path

    @Test("requestShow with non-empty query sets success toast")
    func requestShowNonEmptyQuerySetsSuccessToast() async {
        let writer = StubEventRequestWriter()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: "night fever")

        #expect(writer.calls.count == 1)
        #expect(writer.calls.first?.query == "night fever")
        #expect(vm.toast?.variant == .success)
        #expect(vm.toast?.message == "Thanks — we'll look into it.")
    }

    @Test("requestShow with nil query (CantFindCard path) inserts with nil query and sets success toast")
    func requestShowNilQuerySetsSuccessToast() async {
        let writer = StubEventRequestWriter()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: nil)

        #expect(writer.calls.count == 1)
        #expect(writer.calls.first?.query == nil)
        #expect(vm.toast?.variant == .success)
    }

    @Test("requestShow trims whitespace-only query to nil")
    func requestShowTrimmsWhitespaceOnlyQueryToNil() async {
        let writer = StubEventRequestWriter()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: "   ")

        #expect(writer.calls.count == 1)
        #expect(writer.calls.first?.query == nil)
        #expect(vm.toast?.variant == .success)
    }

    @Test("requestShow trims surrounding whitespace from query")
    func requestShowTrimsSurroundingWhitespace() async {
        let writer = StubEventRequestWriter()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: "  night fever  ")

        #expect(writer.calls.first?.query == "night fever")
    }

    // MARK: - Error path

    @Test("requestShow on error sets error toast")
    func requestShowOnErrorSetsErrorToast() async {
        struct WriteError: Error {}
        let writer = StubEventRequestWriter()
        writer.stubbedError = WriteError()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: "night fever")

        #expect(vm.toast?.variant == .error)
        #expect(vm.toast?.message == "We couldn't send your request. Please try again.")
    }

    @Test("requestShow on error does not alter the query property")
    func requestShowOnErrorDoesNotClearQuery() async {
        struct WriteError: Error {}
        let writer = StubEventRequestWriter()
        writer.stubbedError = WriteError()
        let vm = makeVM(writer: writer)
        vm.query = "night fever"

        await vm.requestShow(query: "night fever")

        #expect(vm.query == "night fever")
    }

    // MARK: - isRequestingShow

    @Test("isRequestingShow is false after successful request")
    func isRequestingShowFalseAfterSuccess() async {
        let writer = StubEventRequestWriter()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: "test")

        #expect(vm.isRequestingShow == false)
    }

    @Test("isRequestingShow goes false even when writer throws (defer)")
    func isRequestingShowGosFalseOnError() async {
        struct WriteError: Error {}
        let writer = StubEventRequestWriter()
        writer.stubbedError = WriteError()
        let vm = makeVM(writer: writer)

        await vm.requestShow(query: "test")

        #expect(vm.isRequestingShow == false)
    }

    @Test("isRequestingShow is true while write is in flight and false after completion")
    func isRequestingShowTrueDuringWriteAndFalseAfter() async {
        // Use a delayed stub so we can observe the in-flight state.
        let writer = StubEventRequestWriter()
        writer.sleepDuration = .milliseconds(50)
        let vm = makeVM(writer: writer)

        let task = Task { await vm.requestShow(query: "test") }

        // Yield once to let the requestShow task start and reach the writer's sleep.
        // Because everything runs on MainActor (cooperative), one yield is enough for
        // requestShow to execute synchronously up to the first await (writer.create).
        await Task.yield()

        #expect(vm.isRequestingShow == true)

        await task.value
        #expect(vm.isRequestingShow == false)
    }
}
