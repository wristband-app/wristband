# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

---

## Project

Wristband is a native iOS application built with SwiftUI targeting iOS 26.4+.

| | |
|---|---|
| **Xcode project** | `wristband/wristband.xcodeproj` |
| **Scheme** | `wristband` |
| **Bundle ID** | `com.wristband.wristband` |
| **Swift** | Swift 6, SwiftUI |
| **iOS deployment target** | 26.4 |

---

## Build and Test

Use `scripts/xc.sh` from the repository root for every local build and test. It picks one iOS 26.4+ simulator (preferring one already booted), runs one `xcodebuild` at a time, turns off cloned simulators and index-while-building, writes the full log to `$TMPDIR/wristband-xc/<checkout>/` and returns xcodebuild's exit status. Run it with no arguments for usage. Don't hand-roll `xcodebuild` commands unless the script can't do the job, and then reuse its flags.

**What needs a simulator:** every test run. `wristbandTests` is hosted in the app (`TEST_HOST`) and `wristbandUITests` drives it from a runner app, so tests always boot one simulator. `scripts/xc.sh build` and `release` compile without booting it. There is no Swift package in the repo, so `swift test` doesn't apply. SQL and edge-function changes don't need Xcode. They run in the `supabase` CI job, and locally `deno test supabase/functions/<fn>/` works.

### Level 1: while developing
- After each meaningful change, run `scripts/xc.sh test <Suite> [<Suite> ...]` for the suites covering the code you touched (Swift Testing `@Suite` struct names, e.g. `LogSheetViewModelTests`). If you only need to know whether it compiles, use `scripts/xc.sh build`.
- Don't run the full suite, UI tests or a Release build here.
- Give `scripts/xc.sh test` a long Bash timeout (10 minutes). If it exits 75 and the running xcodebuild has run longer than that timeout and isn't yours or another checkout's live run, it's orphaned from a killed call: `kill` it.
- Builds are incremental, so don't `clean` or delete DerivedData. Use `retest` only to rerun with no code changes, e.g. while checking a suspected flaky test.

### Level 2: before committing
- Run `scripts/xc.sh build`. It compiles the app and both test targets, so a test file that no longer compiles fails here.
- Run `scripts/xc.sh test <Suites>` for every suite related to the change, plus the suites for any caller you changed.
- Run the full `scripts/xc.sh test` instead when the change touches shared code: `Shared/`, Supabase clients, the offline write queue (`PendingWristband*`), app startup, the Xcode project or build settings, or when you can't tell which suites cover it.
- Fix failures before committing (see "Failing tests").

### Level 3: before opening or merging a PR
- Run the full `scripts/xc.sh test` (all of `wristbandTests`) once on the final diff.
- Run `scripts/xc.sh release` when the change touches `#Preview`, `#if DEBUG`, fixtures, xcconfig or build settings. A Release build once broke on a `return` inside `#Preview`.
- Run `scripts/xc.sh ui` (launch smoke test) only for launch, root navigation or app-lifecycle changes, or when asked.
- "Full suite" means all of `wristbandTests` plus the UI launch smoke test (`testExample`). The template's `testLaunchPerformance` and per-configuration launch screenshots assert nothing and are deliberately not part of the gate.
- GitHub Actions then runs the full gate on the PR: build-for-testing, all `wristbandTests`, the UI launch smoke test and a Release build. It also runs the `supabase` job when `supabase/` changes. **Merge only when every check is green.** This repo's GitHub plan can't enforce required checks or a merge queue, so this rule is the gate. Never merge a red or pending PR.

### Failing tests
- Read the full log in `$TMPDIR/wristband-xc/<checkout>/`, find the root cause and fix it at the source.
- Never skip, delete, disable or loosen a test, widen a timeout or retry until green to get past a failure.
- If a failure looks pre-existing, prove it on `main` (same command) before calling it unrelated. Then report it and open an issue rather than ignoring it.
- In tests, use `try #require(...)` before subscripting or force-unwrapping. A test that crashes takes down the whole test host, and every later test reports as failed.

### Toolchain
- CI pins Xcode 26.4 (`ios.yml`).
- If `xcode-select -p` points at the Command Line Tools, the script sets `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. To fix it permanently, run `sudo xcode-select -s /Applications/Xcode.app` yourself.
- A newer local Xcode can reject code that CI accepts. Treat CI's result as the merge gate, and fix new-compiler errors in their own PR.

---

## Architecture

The app is in early scaffolding. As features are added, follow this structure:

```
wristband/wristband/
├── <Feature>/
│   ├── <Feature>View.swift           # SwiftUI view
│   ├── <Feature>ViewModel.swift      # @Observable state class
│   └── <Feature>Model.swift          # Data types / domain models
├── Shared/
│   ├── Components/                   # Reusable SwiftUI views
│   ├── Design/                       # Colors, typography, spacing tokens
│   └── Extensions/                   # Swift extensions
└── App/
    ├── wristbandApp.swift
    └── ContentView.swift
```

Organize by feature. Views own presentation only. Business logic and async operations live in `@Observable` classes (not in views). Shared components belong in `Shared/`.

---

## Code Conventions

- **Swift 6** — project uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`
- Prefer `@Observable` over `ObservableObject`
- Use `async/await`; avoid completion handlers
- SF Symbols for all icons
- Every new View needs a `#Preview` macro with representative data
- Handle loading, error, and empty states for all async operations
- Support Dynamic Type (wristband-ui type tokens, each `relativeTo:` a text style; no hardcoded sizes)
- Apply accessibility labels/hints to non-obvious interactive elements

---

## Design

Design references live in `docs/design/references/`. The v4 design system (tokens, components, motion, accessibility) is the `wristband-ui` skill in `.claude/skills/wristband-ui/`; it supersedes the TBD tables in `docs/design/design-system.md`.

The aesthetic is clean, polished, and modern — inspired by concert and live-event culture.

Do not redesign approved screens. Reproduce design references accurately.

---

## Git Workflow

- Use feature branches; never develop directly on `main`
- Conventional commits: `feat:`, `fix:`, `refactor:`, `test:`
- Follow the build loop in `PROGRESS.md` (user-authorized 2026-11-16). Once a ticket's gates pass (build + `wristbandTests`, reviewer APPROVED, user preview check for UI), commit, push the branch and open a PR with `Closes #N`. Squash-merge it when GitHub Actions is green, delete the branch and pull `main`.
- Still the user's call: release tags (`v0.F<n>`), hosted Supabase `db push`, and anything destructive (force-push, history rewrites, deleting data)
- Do NOT append AI attribution (`Co-Authored-By: Claude`) to commits or PRs
- Configured author: `jordanantonio <jordanantonio727@gmail.com>` (global gitconfig)

---

## CI rules

- The full suite must pass on the proposed merge result before anything reaches `main`. Use a merge queue where available. Test selection may shorten PR feedback only after the full-suite merge gate is verified.
- Surface failures. Fix flaky checks at the source. No automatic retries, skipped tests, wider timeouts or `continue-on-error` to hide them.
- Preserve or improve existing validation. Keep authorization, privacy, migration and concurrency tests.
- To audit or speed up CI, run `/optimize-ci` (`.claude/skills/optimize-ci/SKILL.md`).

---

## AI Development Workflow

Pipeline artifacts are stored in `.pipeline/<feature-slug>/`. They are gitignored.

**Architecture graph:** read `graphify-out/GRAPH_REPORT.md` (or `graphify query "<question>"`) before planning a ticket, and pass the relevant findings to the planner and reviewer. After a ticket merges, refresh it with `/graphify . --update`. `graphify-out/` is gitignored and local to each machine. Reuse existing patterns. Don't rewrite working features unless it clearly cleans something up.

### Skills and agents

Skills are preloaded per agent via the `skills:` list in each agent's frontmatter (`.claude/agents/*.md`). The main session shapes work into GitHub Issues with `/grill-me`, `/to-spec`, `/to-tickets` and `/wayfinder` (user-only; not preloadable).

Rules:
- **All UI goes through `WristbandView` and the `Shared/Design/` tokens** defined by the `wristband-ui` skill. No hand-built wristbands, no raw hex/sizes/springs in views.
- Only `developer` preloads `wristband-ui` and `swiftui-expert-skill`. The reviewer loads `wristband-ui` only for UI diffs.
- The reviewer is the only review pass. Don't also run `/code-review`, `/ponytail-review` or `/ponytail-audit` on the same change. Matt Pocock's skill is `mattpocock-skills:code-review`, not the built-in `/code-review`.
- Every Supabase table ships with Row Level Security policies in the same migration.
- Ponytail's SubagentStart hook is turned off for every subagent (`PONYTAIL_SUBAGENT_MATCHER` in `.claude/settings.json`). Agents get Ponytail only through `skills:`.

---

## MacBook Air Efficiency

- One `xcodebuild` at a time across the whole session, including subagents. `scripts/xc.sh` exits 75 if another one is running, so wait instead of starting a second.
- One simulator. Never pass `-parallel-testing-enabled YES` or a second `-destination`.
- Build in the main checkout. A git worktree has its own DerivedData, so its first build is a full cold build. Use worktrees for non-build work, or accept that cost knowingly.
- Don't open the Xcode GUI or Simulator.app. Command-line tools cover building, testing and screenshots (see `PROGRESS.md` working notes).
- At the end of a session, or before a long pause, run `scripts/xc.sh stop` to free the simulator's RAM.
- Use Sonnet for implementation and testing, and Opus for planning and review only.
- Don't add background services or Docker.
