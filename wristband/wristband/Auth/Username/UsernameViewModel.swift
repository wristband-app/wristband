//
//  UsernameViewModel.swift
//  wristband
//
//  Observable state machine for the A09 username picker (F1-04).
//  Owns debounced availability checks, suggestion probing, and the save flow.
//
//  State transitions:
//    typing → helperTooShort | errorTooLong | errorFormat | checking
//    checking → available | taken | checkError
//    Continue tapped → isSaving=true → available (stays) → onSuccess
//                                     → taken (23505 race) | savingError
//

import Observation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "UsernameViewModel")

// MARK: - UsernameViewState

/// All possible UI states for the username picker screen.
///
/// Declared at top level (not nested inside `UsernameViewModel`) so the
/// `Equatable` conformance is nonisolated and usable in test assertions.
enum UsernameViewState: Equatable {
    /// < 3 characters — Secondary helper, Ink outline.
    case helperTooShort
    /// > 20 characters — Danger message, error outline.
    case errorTooLong
    /// Disallowed characters — Danger message, error outline.
    case errorFormat
    /// Mid-debounce — Secondary "Checking…", Ink outline.
    case checking
    /// Name is available — wbAvailable message, Ink outline, CTA enabled.
    case available
    /// Name is taken — Danger message, error outline, suggestion pills shown.
    case taken(suggestions: [String])
    /// Network error during availability check — Secondary message, Ink outline.
    case checkError
    /// Save call failed (non-race) — Danger message shown above CTA.
    case savingError(String)
}

// MARK: - UsernameViewModel

@MainActor
@Observable
final class UsernameViewModel {

    // MARK: - Published state

    private(set) var state: UsernameViewState = .helperTooShort

    /// Bound to the TextField. Write triggers `onInputChange(_:)` via `.onChange`.
    var input: String = ""

    private(set) var isSaving: Bool = false

    // MARK: - Computed

    /// `true` only when the name is confirmed available and no save is in progress.
    var canContinue: Bool { state == .available && !isSaving }

    /// `true` for the three Danger states that show the error outline on the field.
    var fieldIsError: Bool {
        switch state {
        case .errorTooLong, .errorFormat, .taken: return true
        default: return false
        }
    }

    // MARK: - Private

    private let checker: any UsernameChecker
    private let debounceDuration: Duration

    /// Debounce task for the availability check. Cancelled on each new keystroke.
    // nonisolated(unsafe): safe because only MainActor code writes this;
    // nonisolated access is needed so deinit can cancel any in-flight task.
    @ObservationIgnored nonisolated(unsafe) private var debounceTask: Task<Void, Never>?

    // MARK: - Init

    /// - Parameters:
    ///   - checker: Availability and save implementation; inject a stub in tests.
    ///   - debounceDuration: Delay before triggering the availability probe.
    ///     Pass `.milliseconds(0)` in unit tests to skip the wait.
    init(checker: any UsernameChecker, debounceDuration: Duration = .milliseconds(350)) {
        self.checker = checker
        self.debounceDuration = debounceDuration
    }

    deinit {
        debounceTask?.cancel()
    }

    // MARK: - Pending-work synchronisation

    /// Awaits any in-flight debounce / availability-check task and returns when
    /// the view model is quiescent. Call this in unit tests after `onInputChange`
    /// instead of a polling loop.
    func awaitPendingWork() async {
        await debounceTask?.value
    }

    // MARK: - Input change

    /// Called on every change to `input` (via the view's `.onChange` modifier).
    ///
    /// Flow:
    ///  1. Normalise (lowercase, drop disallowed chars). Write back if different;
    ///     `.onChange` fires once more with the normalised value and that call
    ///     proceeds from step 2 onward.
    ///  2. Cancel any in-flight debounce task.
    ///  3. Synchronous validation (too-short, too-long, bad format).
    ///  4. If format OK: set `.checking` and schedule the debounced probe.
    func onInputChange(_ newValue: String) {
        let normalised = normalise(newValue)
        // Write normalised back; onChange fires again — that second call proceeds normally.
        if input != normalised {
            input = normalised
            return
        }

        debounceTask?.cancel()
        debounceTask = nil

        if let errorState = syncValidate(normalised) {
            state = errorState
            return
        }

        // Format is valid — set checking and schedule the network probe.
        state = .checking
        let name = normalised
        debounceTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: debounceDuration)
                guard !Task.isCancelled else { return }
                let taken = try await checker.isTaken(name)
                if taken {
                    let suggestions = await generateAvailableSuggestions(from: name)
                    state = .taken(suggestions: suggestions)
                } else {
                    state = .available
                }
            } catch is CancellationError {
                // A newer keystroke cancelled this task; leave the current state.
            } catch {
                logger.error("Availability check failed: \(error)")
                state = .checkError
            }
        }
    }

    // MARK: - Save

    /// Saves `input` to the user's profile row.
    ///
    /// Writes the saved username into `auth.currentUsername`, then calls
    /// `onSuccess` so the view only needs to advance the router.
    /// Errors transition to `.taken` (23505 race) or `.savingError` (other failures).
    ///
    /// - Parameters:
    ///   - auth: The `AuthStore` whose `currentUsername` is updated on success.
    ///   - onSuccess: Called on the main actor after a successful save (routing only).
    func save(auth: AuthStore, onSuccess: @escaping () -> Void) async {
        guard canContinue else { return }
        isSaving = true
        let saved = input
        do {
            try await checker.save(saved)
            isSaving = false
            auth.currentUsername = saved
            onSuccess()
        } catch UsernameCheckerError.uniqueViolation {
            // Someone took the name between our check and save — regenerate suggestions.
            let suggestions = await generateAvailableSuggestions(from: saved)
            state = .taken(suggestions: suggestions)
            isSaving = false
        } catch {
            logger.error("Username save failed: \(error)")
            state = .savingError("Couldn't save. Please try again.")
            isSaving = false
        }
    }

    // MARK: - Debug / preview

#if DEBUG
    /// Preview-only initializer that seeds a specific starting state without async work.
    /// Do not use in production paths.
    convenience init(previewState: UsernameViewState, previewInput: String = "") {
        struct NoOpChecker: UsernameChecker, @unchecked Sendable {
            func isTaken(_: String) async throws -> Bool { false }
            func save(_: String) async throws {}
        }
        self.init(checker: NoOpChecker(), debounceDuration: .zero)
        self.state = previewState
        self.input = previewInput
    }
#endif

    // MARK: - Private helpers

    /// Probes each candidate from `generateSuggestions(from:)` for availability
    /// in parallel, preserves the original order, and returns up to three
    /// available names.
    private func generateAvailableSuggestions(from name: String) async -> [String] {
        let candidates = generateSuggestions(from: name)
        guard !candidates.isEmpty else { return [] }

        var indexedResults = [(index: Int, taken: Bool)]()
        await withTaskGroup(of: (Int, Bool).self) { group in
            for (index, candidate) in candidates.enumerated() {
                group.addTask { [checker] in
                    let taken = (try? await checker.isTaken(candidate)) ?? true
                    return (index, taken)
                }
            }
            for await result in group {
                indexedResults.append(result)
            }
        }

        indexedResults.sort { $0.index < $1.index }
        let available = indexedResults.compactMap { idx, taken in
            taken ? nil : candidates[idx]
        }
        return Array(available.prefix(3))
    }
}
