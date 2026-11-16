//
//  UsernameViewModelTests.swift
//  wristbandTests
//
//  State-machine and save-flow tests for UsernameViewModel (F1-04).
//  Uses StubUsernameChecker — no network calls.
//  Spec: .pipeline/f1-username/spec.md § Testing Strategy
//

import Testing
@testable import wristband

// MARK: - Stub

/// In-memory implementation of `UsernameChecker` for unit tests.
/// All calls are instantaneous (debounceDuration must be .zero in the ViewModel).
final class StubUsernameChecker: UsernameChecker, @unchecked Sendable {
    /// Names that `isTaken` will report as taken.
    var takenNames: Set<String> = []
    /// When non-nil, `save` throws this error.
    var saveError: Error?
    /// Count of `isTaken` calls received.
    private(set) var isTakenCallCount = 0
    /// Usernames passed to `save`.
    private(set) var savedUsernames: [String] = []

    func isTaken(_ username: String) async throws -> Bool {
        isTakenCallCount += 1
        return takenNames.contains(username)
    }

    func save(_ username: String) async throws {
        savedUsernames.append(username)
        if let error = saveError { throw error }
    }
}

// MARK: - Suite

@MainActor
@Suite("UsernameViewModel")
struct UsernameViewModelTests {

    // MARK: - Helpers

    private func makeViewModel(
        taken: Set<String> = [],
        saveError: Error? = nil
    ) -> (UsernameViewModel, StubUsernameChecker) {
        let stub = StubUsernameChecker()
        stub.takenNames = taken
        stub.saveError = saveError
        // debounceDuration: .zero skips the Task.sleep — tests run immediately.
        let vm = UsernameViewModel(checker: stub, debounceDuration: .zero)
        return (vm, stub)
    }

    /// Simulates the view's binding + `.onChange` pattern:
    /// the binding writes `input`, then `onChange` calls `onInputChange`.
    private func typeInput(_ value: String, into vm: UsernameViewModel) {
        vm.input = value
        vm.onInputChange(value)
    }

    // MARK: - Initial state

    @Test("initial state is .helperTooShort")
    func initialStateIsHelperTooShort() {
        let (vm, _) = makeViewModel()
        #expect(vm.state == .helperTooShort)
        #expect(vm.canContinue == false)
    }

    // MARK: - Synchronous validation

    @Test("two-character input → .helperTooShort, canContinue false")
    func twoCharInputIsHelperTooShort() {
        let (vm, _) = makeViewModel()
        typeInput("ab", into: vm)
        #expect(vm.state == .helperTooShort)
        #expect(vm.canContinue == false)
    }

    @Test("21-character input → .errorTooLong")
    func twentyOneCharInputIsErrorTooLong() {
        let (vm, _) = makeViewModel()
        typeInput(String(repeating: "a", count: 21), into: vm)
        #expect(vm.state == .errorTooLong)
    }

    // MARK: - Availability check

    @Test("valid free name → .available, canContinue true")
    func validFreeNameBecomesAvailable() async {
        let (vm, _) = makeViewModel(taken: [])
        typeInput("abc", into: vm)
        await vm.awaitPendingWork()
        #expect(vm.state == .available)
        #expect(vm.canContinue == true)
    }

    @Test("taken name → .taken with suggestions, fieldIsError true")
    func takenNameBecomesTaken() async {
        let (vm, _) = makeViewModel(taken: ["jordan"])
        typeInput("jordan", into: vm)
        await vm.awaitPendingWork()
        if case .taken(let suggestions) = vm.state {
            #expect(!suggestions.isEmpty)
            #expect(vm.fieldIsError == true)
            #expect(vm.canContinue == false)
        } else {
            Issue.record("Expected .taken, got \(vm.state)")
        }
    }

    // MARK: - Normalisation via onInputChange

    @Test("uppercase input is normalised to lowercase")
    func uppercaseIsNormalised() {
        let (vm, _) = makeViewModel()
        // Simulate the user pasting uppercase (no pre-seed needed; normalise write-back is the behaviour under test).
        vm.input = "JORDAN"
        vm.onInputChange("JORDAN")
        // After normalise write-back, input should be lowercase.
        #expect(vm.input == "jordan")
    }

    // MARK: - Debounce / task cancellation

    @Test("rapid keystrokes cancel earlier checks; only last name calls isTaken")
    func rapidKeystrokesCancelEarlierChecks() async {
        let (vm, stub) = makeViewModel(taken: [])
        // First valid input creates a debounce task (suspended at Task.sleep).
        typeInput("abc", into: vm)
        // Immediately overwrite with a longer input — cancels the "abc" task.
        typeInput("abcd", into: vm)
        // Await the in-flight task (only "abcd"'s task is live at this point).
        await vm.awaitPendingWork()
        // Only one isTaken call: for "abcd".
        #expect(stub.isTakenCallCount == 1)
        #expect(vm.state == .available)
    }

    // MARK: - Save success

    @Test("save success calls checker.save once, sets auth.currentUsername, invokes onSuccess")
    func saveSuccessCallsOnSuccess() async {
        let (vm, stub) = makeViewModel(taken: [])
        typeInput("abc", into: vm)
        await vm.awaitPendingWork()
        #expect(vm.state == .available)

        let authStore = AuthStore(client: nil)
        var onSuccessCalled = false
        await vm.save(auth: authStore) { onSuccessCalled = true }

        #expect(stub.savedUsernames == ["abc"])
        #expect(authStore.currentUsername == "abc")
        #expect(onSuccessCalled == true)
        #expect(vm.isSaving == false)
    }

    // MARK: - Save 23505 unique-violation race

    @Test("save 23505 violation → .taken with suggestions, isSaving resets")
    func saveUniqueViolationReturnsTaken() async {
        let (vm, _) = makeViewModel(
            taken: [],
            saveError: UsernameCheckerError.uniqueViolation
        )
        typeInput("abc", into: vm)
        await vm.awaitPendingWork()
        #expect(vm.state == .available)

        var successCalled = false
        await vm.save(auth: AuthStore(client: nil)) { successCalled = true }

        #expect(successCalled == false, "onSuccess must not fire on a 23505 violation")
        #expect(vm.isSaving == false)
        if case .taken = vm.state {
            // expected
        } else {
            Issue.record("Expected .taken after 23505 violation, got \(vm.state)")
        }
    }

    // MARK: - Save other error

    @Test("save other error → .savingError, isSaving resets")
    func saveOtherErrorSetsSavingError() async {
        struct TestError: Error {}
        let (vm, _) = makeViewModel(taken: [], saveError: TestError())
        typeInput("abc", into: vm)
        await vm.awaitPendingWork()
        #expect(vm.state == .available)

        await vm.save(auth: AuthStore(client: nil)) {}

        #expect(vm.isSaving == false)
        if case .savingError = vm.state {
            // expected
        } else {
            Issue.record("Expected .savingError after a network error, got \(vm.state)")
        }
    }

    // MARK: - Save guard

    @Test("save is a no-op when canContinue is false")
    func saveIsNoOpWhenCannotContinue() async {
        let (vm, stub) = makeViewModel()
        // State is .helperTooShort → canContinue == false.
        await vm.save(auth: AuthStore(client: nil)) {}
        #expect(stub.savedUsernames.isEmpty)
    }

    // MARK: - fieldIsError

    @Test("fieldIsError is false for non-error states")
    func fieldIsErrorFalseForNonErrorStates() {
        let (vm, _) = makeViewModel()
        typeInput("ab", into: vm)  // .helperTooShort
        #expect(vm.fieldIsError == false)
    }

    @Test("fieldIsError is true for errorTooLong")
    func fieldIsErrorTrueForErrorTooLong() {
        let (vm, _) = makeViewModel()
        typeInput(String(repeating: "a", count: 21), into: vm)
        #expect(vm.fieldIsError == true)
    }

    // MARK: - savingError recovery

    @Test("onInputChange after .savingError clears the error on the next keystroke")
    func onInputChangeAfterSavingErrorClearsError() async {
        struct TestError: Error {}
        let (vm, _) = makeViewModel(taken: [], saveError: TestError())
        typeInput("abc", into: vm)
        await vm.awaitPendingWork()
        #expect(vm.state == .available)

        // Trigger a save failure to land in .savingError.
        await vm.save(auth: AuthStore(client: nil)) {}
        if case .savingError = vm.state {
            // expected — now type a new character to clear it
        } else {
            Issue.record("Expected .savingError before recovery test, got \(vm.state)")
            return
        }

        // Any keystroke must leave .savingError.
        typeInput("abcd", into: vm)
        // After normalisation write-back and sync validation, state must no longer be .savingError.
        // "abcd" is 4 chars — format OK — so state goes to .checking (debounce not yet resolved).
        if case .savingError = vm.state {
            Issue.record("State was still .savingError after onInputChange — error was not cleared")
        } else {
            // Any non-savingError state is acceptable (helperTooShort, checking, etc.).
        }
    }
}
