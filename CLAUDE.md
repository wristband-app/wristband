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

## Build and Test Commands

Run from the repository root (`/Users/jordanantonio/Projects/wristband`).

**Detect an available simulator (run this first).** Only iOS 26.4+ runtimes qualify, because that is the deployment target. iPhones are preferred. This is the same logic as `.github/workflows/ios.yml`.
```bash
DEST=$(xcrun simctl list devices available -j | python3 -c "
import json,sys,re
d=json.load(sys.stdin)
candidates=[]
for rt,devs in d['devices'].items():
    m=re.fullmatch(r'com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)-(\d+)',rt)
    if not m or (int(m.group(1)),int(m.group(2)))<(26,4):
        continue
    candidates+=[dev for dev in devs if dev['isAvailable']]
candidates.sort(key=lambda dev:0 if 'iPhone' in dev['name'] else 1)
if candidates:
    print('platform=iOS Simulator,id='+candidates[0]['udid'])
" 2>/dev/null || echo "")
echo "$DEST"
```

If empty, create a simulator:
```bash
UDID=$(xcrun simctl create "iPhone 16 Pro" \
  com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro \
  com.apple.CoreSimulator.SimRuntime.iOS-26-4)
DEST="platform=iOS Simulator,id=$UDID"
```

**Build:**
```bash
xcodebuild build -project wristband/wristband.xcodeproj -scheme wristband -destination "$DEST" -configuration Debug
```

**Unit tests:**
```bash
xcodebuild test -project wristband/wristband.xcodeproj -scheme wristband -destination "$DEST" -only-testing:wristbandTests
```

**All tests:**
```bash
xcodebuild test -project wristband/wristband.xcodeproj -scheme wristband -destination "$DEST"
```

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

## AI Development Workflow

**Skills (invoke with `/`):**

| Skill | Usage |
|-------|-------|
| `/dev <feature>` | Full pipeline: plan → implement → test → review |
| `/build-verify` | Build the app and run tests |
| `/implement-design <path>` | Translate a design reference to SwiftUI |
| `/design-review <ViewName>` | Review implementation against design reference |

**Agents** (`.claude/agents/`):

| Agent | Model | Role |
|-------|-------|------|
| `planner` | Opus | Produces implementation specs in `.pipeline/<feature>/spec.md` |
| `developer` | Sonnet | Implements features from spec; writes to `.pipeline/<feature>/implementation.md` |
| `tester` | Sonnet | Writes tests, runs builds; writes to `.pipeline/<feature>/test-report.md` |
| `reviewer` | Opus | Read-only review; returns APPROVED or CHANGES REQUESTED |
| `debugger` | Sonnet | Ad hoc: root-causes a failing build/test or bug, then makes the smallest fix |

Pipeline artifacts are stored in `.pipeline/<feature-slug>/`. They are gitignored.

**Architecture graph:** read `graphify-out/GRAPH_REPORT.md` (or `graphify query "<question>"`) before planning a ticket, and pass the relevant findings to the planner and reviewer. After a ticket merges, refresh it with `/graphify . --update`. `graphify-out/` is gitignored and local to each machine. Reuse existing patterns. Don't rewrite working features unless it clearly cleans something up.

### Skills and agents

Skills are preloaded per agent via the `skills:` list in each agent's frontmatter.

| Agent | Does | Skills |
|-------|------|--------|
| *you, main session* | Shape work into GitHub Issues | `/grill-me`, `/to-spec`, `/to-tickets`, `/wayfinder` (user-only; not preloadable) |
| `planner` | One ticket → `spec.md`, sized for one developer pass | none preloaded |
| `developer` | All implementation (SwiftUI + Supabase) | `wristband-ui`, `swiftui-expert-skill`, `ponytail:ponytail`, `mattpocock-skills:tdd` |
| `tester` | Tests, builds, test report | none |
| `reviewer` | One pass: spec + standards, over-engineering, UI compliance | `mattpocock-skills:code-review`, `ponytail:ponytail-review`; invokes `wristband-ui` for UI diffs |
| `debugger` | Ad-hoc root-cause + smallest fix | `mattpocock-skills:diagnosing-bugs`, `ponytail:ponytail` |

Rules:
- **All UI goes through `WristbandView` and the `Shared/Design/` tokens** defined by the `wristband-ui` skill. No hand-built wristbands, no raw hex/sizes/springs in views.
- Only `developer` preloads `wristband-ui` and `swiftui-expert-skill`. The reviewer loads `wristband-ui` only for UI diffs.
- The reviewer is the only review pass. Don't also run `/code-review`, `/ponytail-review` or `/ponytail-audit` on the same change. Matt Pocock's skill is `mattpocock-skills:code-review`, not the built-in `/code-review`.
- Every Supabase table ships with Row Level Security policies in the same migration.
- Ponytail's SubagentStart hook is turned off for every subagent (`PONYTAIL_SUBAGENT_MATCHER` in `.claude/settings.json`). Agents get Ponytail only through `skills:`.

---

## MacBook Air Efficiency

- Run builds and tests sequentially, not in parallel
- Use `-only-testing:wristbandTests` before running full test suites
- Use Sonnet for implementation and testing; Opus for planning and review only
- Do not launch multiple simulators
- Do not add background services or Docker
