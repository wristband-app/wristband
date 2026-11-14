---
name: build-verify
description: Build the Wristband app and run the test suite. Reports build success/failure, test results, and any errors. Run from the repository root.
allowed-tools:
  - Bash
  - Read
---

You are verifying the Wristband iOS build and test suite.

Run all commands from the repository root: `/Users/jordanantonio/Projects/wristband`

---

## Step 1 — Detect Available Simulator

```bash
DEST=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)
for rt,devs in d['devices'].items():
    if 'iOS' in rt:
        for dev in devs:
            if dev['isAvailable']:
                print('platform=iOS Simulator,id=' + dev['udid'])
                raise SystemExit(0)
" 2>/dev/null || echo "")
echo "Detected destination: $DEST"
```

If `$DEST` is empty, create a simulator:
```bash
UDID=$(xcrun simctl create "iPhone 16 Pro" \
  com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro \
  com.apple.CoreSimulator.SimRuntime.iOS-26-4)
DEST="platform=iOS Simulator,id=$UDID"
echo "Created simulator: $UDID"
```

---

## Step 2 — Build

```bash
xcodebuild build \
  -project wristband/wristband.xcodeproj \
  -scheme wristband \
  -destination "$DEST" \
  -configuration Debug \
  2>&1 | grep -E "(error:|warning:|Build succeeded|BUILD FAILED|note:)" | head -30
echo "Exit: $?"
```

Record:
- Exit code (0 = success)
- Compiler errors with file and line
- Compiler warnings (summarize count)

---

## Step 3 — Unit Tests

```bash
xcodebuild test \
  -project wristband/wristband.xcodeproj \
  -scheme wristband \
  -destination "$DEST" \
  -only-testing:wristbandTests \
  2>&1 | grep -E "(Test Suite|Test Case|passed|failed|error:|Executed)" | head -50
```

---

## Step 4 — UI Tests (on request only)

UI tests require a running simulator and are slow. Only execute if the user explicitly requested UI test verification:

```bash
xcodebuild test \
  -project wristband/wristband.xcodeproj \
  -scheme wristband \
  -destination "$DEST" \
  -only-testing:wristbandUITests \
  2>&1 | grep -E "(Test Suite|Test Case|passed|failed|error:|Executed)" | head -50
```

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
Do NOT run multiple simulators simultaneously.
