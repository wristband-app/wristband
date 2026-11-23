---
name: build-verify
description: Build the Wristband app and run the test suite. Reports build success/failure, test results, and any errors. Run from the repository root.
allowed-tools:
  - Bash
  - Read
---

You are verifying the Wristband iOS build and test suite.

Run from the repository root, using `scripts/xc.sh` (see "Build and Test" in `CLAUDE.md`).

## Steps

1. `scripts/xc.sh build`: compiles the app and both test targets. Record the exit code, errors with file:line and a warning count.
2. `scripts/xc.sh test`: the full `wristbandTests`. If the user named suites, pass them (`scripts/xc.sh test SuiteA SuiteB`) instead.
3. `scripts/xc.sh release`: only if the user asked, or the change touches `#Preview`, `#if DEBUG` or build settings.
4. `scripts/xc.sh ui`: the UI launch smoke test, only when the user asks for UI tests.

Each command prints the key lines and `exit N`. The full log is in `$TMPDIR/wristband-xc/<command>.log`. Read it for failures.

---

## Report

Provide a clear summary:

```
Build Verification — Wristband
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
Simulator:  <name and ID>

Build:  ✓ Succeeded / ✗ Failed
  Errors:   <count> — <file:line description>
  Warnings: <count>

Unit Tests:  ✓ <X> passed  ✗ <Y> failed  ⊘ <Z> skipped
  Failed: <test name> — <error message>

UI Tests:  Not run / ✓ <X> passed  ✗ <Y> failed

Unavailable dependencies:
  <list anything that prevented a step, or "None">
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

Do NOT claim success without actual passing output from xcodebuild.
Do NOT run multiple simulators or concurrent xcodebuild runs (the script exits 75 if one is running).
