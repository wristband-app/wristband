# Wristband — Agent Instructions

Shared instructions for all coding agents working in this repository.

## Project

| | |
|---|---|
| **Xcode project** | `wristband/wristband.xcodeproj` |
| **Scheme** | `wristband` |
| **Bundle ID** | `com.wristband.wristband` |
| **Swift** | Swift 6 compiler, SwiftUI, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` |
| **Language mode** | `SWIFT_VERSION = 5.0` (preserve until migration is scoped) |
| **iOS target** | 26.4+ |

## Resume & Scope

- Read `PROGRESS.md` (resume point), `ROADMAP.md`, and any active `.pipeline/<feature>/` files (`spec.md`, `implementation.md`). `.pipeline/` is gitignored; keep durable decisions, results, blockers, and next steps in `PROGRESS.md`.
- Inspect branch, status, and diffs before editing. Preserve existing work.
- Work one ticket at a time on a feature branch (`feat/<feature>-<short-name>`); never develop directly on `main`.
- Follow the `PROGRESS.md` build loop: once a ticket's gates pass, commit using conventional commits (`feat:`, `fix:`, `refactor:`, `test:`) with no AI attribution, push, open a PR (`Closes #N`), and squash-merge only when every GitHub Actions check is green.
- User-only actions: release tags (`v0.F<n>`), hosted Supabase `db push`, destructive git or DB operations, new dependencies, major architecture changes, signing/bundle ID changes, and feature checkpoint reviews (F0, F4, F8).
- Fixed decisions in `PROGRESS.md` supersede older unresolved questions. Stop after 3 failed checks on the same ticket and report evidence and blockers.

## Architecture & Conventions

- Organize by feature under `wristband/wristband/<Feature>/`. Shared views live in `Shared/Components/`; design tokens live in `Shared/Design/`.
- Views own presentation only. Business logic and data access live in services or `@Observable` state classes (prefer `@Observable` over `ObservableObject`).
- Prefer `async/await` and structured concurrency. Handle loading, empty, and error states for every async operation.
- Every new View needs a `#Preview` with representative data.
- Use SF Symbols for icons, Dynamic Type through `Shared/Design/` type tokens (no hardcoded sizes), accessible labels/hints on non-obvious controls, and AX5-safe layouts.
- Every Supabase table ships RLS and explicit policies in its creating migration. The client uses the anon key and user session, never service-role keys. Keep secrets in ignored xcconfig/environment files.

## Design

- Approved HTML references live in `design/v8/` (current; built from `design/v8/source/`). `design/v4` to `v7` and `docs/design/explore/` are history: use them only for screens v8 doesn't cover. Reproduce approved screens rather than redesigning.
- Read `.claude/skills/wristband-ui/SKILL.md` and task-relevant references before UI changes or review. Reuse `Shared/Design/` tokens; add missing tokens instead of raw colors, sizes, or springs in feature views.
- Every collectible is a **wristband**, in the colour and pattern `BandStyle(eventID:)` gives its show, rendered through `WristbandView`, `WristbandRing`, `WristbandThumbnail` or `WristbandTower` in `Shared/Components/`.
- MVP is light-only. White labels on orange buttons are the recorded contrast exception.

## Build & Test

Use `scripts/xc.sh` from the repository root for all local builds and tests. It picks one iOS 26.4+ simulator, runs one `xcodebuild` at a time (exits `75` if another is running), writes full logs to `$TMPDIR/wristband-xc/<checkout>/`, and returns `xcodebuild`'s exit status. Preserve full output and exit status; never infer success from a filtered pipeline.

```sh
scripts/xc.sh build                  # compile app + both test targets (no simulator boot)
scripts/xc.sh test [Suite ...]       # targeted @Suite names, or all of wristbandTests
scripts/xc.sh retest [Suite ...]     # rerun without rebuilding (e.g. checking a flake)
scripts/xc.sh release                # Release build
scripts/xc.sh ui                     # UI launch smoke test (testExample)
scripts/xc.sh stop                   # shut down simulator to free RAM
```

SQL and edge-function changes don't need Xcode; run `deno test supabase/functions/<fn>/` locally and rely on the `supabase` CI job.

### Verification levels

- **Level 1 (while developing):** run `scripts/xc.sh test <Suite ...>` for touched suites, or `scripts/xc.sh build` for a compile check. Give test runs a 10-minute timeout.
- **Level 2 (before committing):** run `scripts/xc.sh build` and targeted suites — or full `scripts/xc.sh test` when touching `Shared/`, Supabase clients, `PendingWristband*`, app startup, or the Xcode project/build settings.
- **Level 3 (before opening/merging a PR):** run full `scripts/xc.sh test` once on the final diff. Run `scripts/xc.sh release` if touching `#Preview`, `#if DEBUG`, fixtures, xcconfig, or build settings. Run `scripts/xc.sh ui` for launch, root navigation, or app-lifecycle changes.

### Failing tests & CI

- Read the full log in `$TMPDIR/wristband-xc/<checkout>/` and fix root causes at the source. Never skip, delete, disable, loosen, or retry tests to hide failures.
- If a failure looks pre-existing, verify it on `main` with the same command before calling it unrelated, then report it and open an issue.
- Use `try #require(...)` before subscripting or force-unwrapping in tests so a crash doesn't take down the test host.
- CI pins Xcode 26.4 (`ios.yml`). If `xcode-select -p` points to Command Line Tools, `scripts/xc.sh` sets `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- Merge only when every GitHub Actions check is green (build-for-testing, `wristbandTests`, `testExample`, Release build, and `supabase` when `supabase/` changes).

### MacBook Air limits

- One `xcodebuild` and one simulator at a time (never `-parallel-testing-enabled YES`).
- Keep default DerivedData in the main checkout for incremental builds; don't `clean` or pass a custom `-derivedDataPath`.
- Don't open Xcode GUI or Simulator.app; don't add background services or Docker. Run `scripts/xc.sh stop` at the end of a session.

## Skills

Available skills under `.claude/skills/`:

- `.claude/skills/wristband-ui/SKILL.md`: v8 design system rules and references.
- `.claude/skills/swiftui-expert-skill/SKILL.md`: SwiftUI correctness and API references (verify APIs against Xcode 26.4 SDK).
- `.claude/skills/implement-design/SKILL.md`: design-to-SwiftUI implementation checklist.
- `.claude/skills/optimize-ci/SKILL.md`: GitHub Actions CI audit and optimization.
