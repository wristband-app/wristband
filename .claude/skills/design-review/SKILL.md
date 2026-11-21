---
name: design-review
description: "Review a completed SwiftUI implementation against its original design reference. Compares layout, spacing, typography, colors, and visual hierarchy. Usage: /design-review <ViewName>"
argument-hint: <ViewName or path to Swift file>
allowed-tools:
  - Read
  - Bash
  - Glob
  - Grep
---

You are reviewing a SwiftUI implementation against its original design reference for the Wristband iOS app.

The user has invoked `/design-review <ViewName>`. Execute the following steps.

---

## Step 1 — Find the Implementation

Search for the Swift file:
```bash
find wristband/wristband -name "<ViewName>.swift" 2>/dev/null
```

Read the full file once found.

---

## Step 2 — Find the Design Reference

Check `docs/design/references/` for a matching file (image or document). List what is available:
```bash
ls docs/design/references/ 2>/dev/null
```

If no reference file is found, ask the user to provide the path or confirm whether this view has an approved design reference.

Read `docs/design/screen-specs.md` for any documented spec for this screen.

---

## Step 3 — Attempt a Simulator Screenshot

Try to capture a screenshot from a booted simulator:

```bash
UDID=$(xcrun simctl list devices booted -j 2>/dev/null | python3 -c "
import json,sys
d=json.load(sys.stdin)
for rt,devs in d['devices'].items():
    if 'iOS' in rt:
        for dev in devs:
            print(dev['udid'])
            raise SystemExit(0)
" 2>/dev/null)

if [ -n "$UDID" ]; then
  xcrun simctl io "$UDID" screenshot /tmp/wristband-design-review.png 2>/dev/null && echo "Screenshot captured: /tmp/wristband-design-review.png" || echo "Screenshot failed"
else
  echo "No booted simulator found"
fi
```

If a screenshot is captured, read the image file at `/tmp/wristband-design-review.png` and use it for visual comparison.

If no screenshot is available, perform a code-only review and clearly state this in the report.

---

## Step 4 — Compare

Inspect both the reference and the implementation (and screenshot if available). Evaluate:

| Dimension | What to Check |
|-----------|---------------|
| Layout | Overall composition, element positions, alignment |
| Spacing | Padding and margins match the reference |
| Typography | Font sizes, weights, colors for each text element |
| Colors | Background, text, accent colors match the design system |
| Corner radius | Cards, buttons, images |
| Shadows | Presence, blur, opacity |
| Icons | Correct SF Symbol used, sizing, color |
| Interactive states | Normal, pressed, disabled appearances |
| Loading state | Skeleton or spinner matches reference |
| Empty state | Illustration and message match reference |
| Error state | Error message style matches reference |

---

## Step 5 — Categorize Issues

| Severity | Meaning |
|----------|---------|
| 🔴 Critical | Significant layout deviation, missing screen sections, wrong component used |
| 🟡 Major | Noticeable spacing, color, or typography inconsistency |
| 🟢 Minor | Subtle polish items, pixel-level refinements |

---

## Rules

- Do NOT claim a visual comparison was performed unless you actually examined both the reference image and the screenshot.
- Do NOT modify any source file.
- If no simulator screenshot is available, clearly state: "Code review only — no simulator screenshot captured."
- Base code-only findings on reading the Swift implementation against the reference file.

---

## Output Report

```
Design Review: <ViewName>
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Implementation:  <file path>
Reference:       <reference file path or "not found">
Comparison:      Screenshot + reference / Code only

Issues Found:
  🔴 Critical: <count>
  🟡 Major:    <count>
  🟢 Minor:    <count>

<Detailed issue list with file/line references and corrections>

Overall Verdict:
  Accurate / Minor corrections needed / Significant rework needed
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```
