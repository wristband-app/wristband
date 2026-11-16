# Wristband — shared agent instructions

## Resume and scope

- Read `PROGRESS.md` (shared resume point), then `ROADMAP.md` and the active
  `.pipeline/<feature>/spec.md` and `implementation.md`. Pipeline files are ignored;
  keep durable results, decisions, blockers and next steps in `PROGRESS.md`.
- Inspect branch, status and diffs before editing. Preserve existing work; a handoff
  authorizes continuing its changes, not resetting, stashing or restarting them.
- Work one ticket at a time on a feature branch. Follow the `PROGRESS.md` build loop
  (user-authorized 2026-11-16): once a ticket's gates pass, commit, push, open a PR and
  squash-merge it when CI is green. Release tags, hosted `db push` and destructive git
  operations stay with the user. Use conventional commits; no AI attribution. Never change signing or bundle identifiers casually.
- Fixed decisions in `PROGRESS.md` supersede its older unresolved-question text.
  Unanswered proposals are not approved. Ask before new dependencies, major
  architecture changes, unrelated refactors or destructive migrations. Stop after
  three failed checks on the same ticket; report remaining evidence and blockers.
- Stop at feature checkpoints F0, F4 and F8 for user review.

## App and design rules

- Native SwiftUI, Swift 6 compiler, iOS 26.4+, default MainActor isolation. The
  checked-in project currently uses Swift 5 language mode (`SWIFT_VERSION = 5.0`),
  despite `CLAUDE.md` saying Swift 6; preserve it until migration is scoped. Feature folders;
  shared views in `Shared/Components`, tokens in `Shared/Design`.
- Views own presentation. Business logic/data access belongs in services or
  `@Observable` state classes. Prefer async/await and structured concurrency.
- Every async operation handles loading, empty and error states. Every new View
  has representative `#Preview` data. Use SF Symbols, Dynamic Type through type
  tokens, accessible labels on non-obvious controls, and growing AX5 layouts.
- Approved HTML in `design/v4/screens/` wins on visual values; reproduce it rather
  than redesigning. `docs/design/design-system.md` contains obsolete TBD scaffolding.
- Read `.claude/skills/wristband-ui/SKILL.md` and task-relevant references before UI
  changes/review. Reuse existing design tokens; add missing tokens instead of raw
  colours, sizes or springs in feature views. Every collectible is a **wristband**;
  render through `WristbandView` once F0-04 implements it. Do not invent it early.
- MVP stays light-only. White labels on orange buttons are the recorded contrast
  exception. Preserve unresolved band-orange and other design questions.
- Every Supabase table ships RLS and explicit policies in its creating migration.
  Client uses anon key and session, never service-role keys. Secrets stay in ignored
  xcconfig/environment. No Docker; migrations are verified in CI once available.
  `supabase-swift` is already approved for F0-08 onward.

## Build and test (repository root)

Use `xcrun simctl list devices available` to select an available iOS simulator.
Prefer the existing booted device; do not hardcode a device ID into permanent tooling.
Set `DEST='platform=iOS Simulator,id=<available-UDID>'`, then run sequentially:

```sh
xcodebuild build -project wristband/wristband.xcodeproj -scheme wristband -destination "$DEST" -configuration Debug
xcodebuild test -project wristband/wristband.xcodeproj -scheme wristband -destination "$DEST" -only-testing:wristbandTests
```

Run UI tests only when requested, using `-only-testing:wristbandUITests`; omit the
filter for a requested full suite. An optional `-derivedDataPath /tmp/<task-cache>`
keeps build products outside the repository. Preserve full output and command exit
status; do not infer success from a grep/head pipeline. Never claim tests or visual
checks passed without executing/inspecting them. Builds compile preview definitions;
they do not prove the Xcode canvas rendered. CoreSimulator may require sandbox
escalation; permission errors are environment failures, not app failures.

MacBook Air: one simulator, sequential builds/tests, no background services or Docker.

## Codex workflow and compatible skills

Keep `CLAUDE.md`, `.claude/settings*`, agents, plugins and skills intact for Claude.
Use these existing skill files directly; do not duplicate or bulk-install them:

- `.claude/skills/wristband-ui/SKILL.md`: project design rules and references.
- `.claude/skills/swiftui-expert-skill/SKILL.md`: SwiftUI correctness; read only relevant
  references and verify APIs against the installed SDK. Some references describe
  newer SDKs or are absent; do not assume all advertised APIs exist in Xcode 26.4.
- `.claude/skills/implement-design/SKILL.md` and `design-review/SKILL.md`: implementation
  and comparison checklists. Find references in `design/v4/screens/` first.
- `.claude/skills/build-verify/SKILL.md`: verification checklist; use the commands and
  exit-status handling above instead of its output-filtering shell examples.
- `.claude/skills/dev/SKILL.md` and `.claude/agents/*.md`: stage/role guidance, adapted
  below. Claude frontmatter, slash dispatch and model names are not Codex configuration.

Stages: inspect/resume → plan one ticket → implement → test → review → correct →
report. Reuse existing specs and work; do not restart finished stages. Write evidence
to `.pipeline/<feature>/implementation.md` and `test-report.md`. Review both committed
and uncommitted changes plus new files; `git diff main...HEAD` misses ongoing work.
Use one review pass covering correctness/spec, simplicity, and UI compliance. Allow
at most two automatic review/correction cycles. Do not waive pending visual or user
decision gates just because a build passes.

Execute sequentially in one session unless delegation is requested. If delegation
is authorized and tools are available, issue fresh tasks; no Claude agent process or
conversation transfers. Concurrent writers must have separate worktrees, explicitly
receiving the necessary uncommitted inputs; never share the dirty checkout. Serialize
all Xcode/simulator work. Label a self-review accurately, not as independent approval.

Claude plugins `mattpocock-skills` and `ponytail` are not loaded in this Codex session.
Their hooks, permissions, preloading and model routing do not transfer. Apply the
documented project rules (small scoped fixes, meaningful logic tests, one review)
without claiming to have run unavailable plugin skills. No project MCP servers,
custom command directory or custom hook directory were found at handoff.

Codex instruction/skill references: https://developers.openai.com/codex/guides/agents-md
and https://developers.openai.com/codex/skills . These links explain discovery;
the explicit paths above allow reuse without installing copies.
