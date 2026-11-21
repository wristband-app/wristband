---
name: implement-design
description: "Translate a design reference (screenshot, PNG, HTML mockup, or React prototype) into production SwiftUI for Wristband. Usage: /implement-design <path to reference>"
argument-hint: <path to design reference>
allowed-tools:
  - Read
  - Edit
  - Write
  - Bash
  - Glob
  - Grep
---

You are translating a UI design reference into production SwiftUI for the Wristband iOS app.

The user has invoked `/implement-design <reference>`. Execute the following steps.

---

## Step 1 — Inspect the Reference

Read the file at the provided path.
- If it is an image (PNG, JPG), examine it visually. Note every visual detail.
- If it is an HTML/CSS file, read the full content and parse the layout structure.
- If it is a React component, read and extract the layout hierarchy, styles, and interactions.

---

## Step 2 — Analyze the Design

Extract and document:
- **Visual hierarchy** — what is most prominent, the reading order
- **Layout structure** — stacks, grids, lists, overlays
- **Typography** — font sizes, weights, colors, line heights for each text element
- **Colors** — exact hex values or close approximations; note which are brand, semantic, or decorative
- **Spacing** — padding and margins between elements (approximate in `pt`)
- **Corner radii** — card corners, button shapes
- **Shadows** — blur, offset, opacity
- **Icons** — identify SF Symbol equivalents where possible
- **Interactive elements** — buttons, cards, toggles, gestures
- **States** — loading skeleton, empty message, error message, if shown

---

## Step 3 — Inspect the Codebase

Before writing any code:
1. Read `docs/design/design-system.md` for existing tokens. Reuse them.
2. Search `wristband/wristband/Shared/` for existing components that match elements in the design.
3. Read 2–3 existing views to understand naming and structural conventions.

---

## Step 4 — Plan the Implementation

Decide:
- **View name** — match the screen name (e.g., `DiscoverView`, `EventDetailView`)
- **Sub-components** to extract into separate files
- **State ownership** — `@Observable` ViewModel for async data; `@State` for local UI state
- **New design tokens** to add to `docs/design/design-system.md`

---

## Step 5 — Implement

Write production-quality SwiftUI that accurately reproduces the reference:

**Layout**
- Match the visual hierarchy and spacing from the reference.
- Use `.padding()`, `Spacer()`, `VStack`/`HStack`/`ZStack`/`Grid` as appropriate.
- Handle safe areas with `.ignoresSafeArea(.container, edges: .top)` or `.safeAreaInset` as the design requires.

**Typography**
- Use the wristband-ui type tokens (Plus Jakarta Sans, each `relativeTo:` a Dynamic Type style). Never fixed sizes.
- Apply font weight and color modifiers to match the reference.

**Colors**
- Use the colour tokens from `.claude/skills/wristband-ui/tokens.md` (implemented in `wristband/wristband/Shared/Design/`). Never inline hex values. Ask before adding a colour that isn't in the design system.

**Accessibility**
- Add `.accessibilityLabel` to images and icons.
- Ensure interactive elements have `.accessibilityHint` where the action is not obvious.

**Previews**
- Write a `#Preview` macro with representative sample data showing the default, loading, and empty states.

---

## Step 6 — Build and Verify

Run from the repository root:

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
" 2>/dev/null || echo "platform=iOS Simulator,name=iPhone 16 Pro")

xcodebuild build \
  -project wristband/wristband.xcodeproj \
  -scheme wristband \
  -destination "$DEST" \
  -configuration Debug \
  2>&1 | tail -20
```

Report the build result. Do not claim success without a passing build.

---

## Design Principles

- Reproduce the reference accurately. Do not redesign unless there is a clear HIG violation or platform constraint.
- The Wristband aesthetic is clean, polished, modern — inspired by concert and live-event culture.
- Prefer native SwiftUI layouts over custom drawing.
- Use SF Symbols wherever icons appear.
- Respect Apple's Human Interface Guidelines.

---

## Output Report

After completion, provide:
- Views created (file paths)
- Sub-components extracted
- Design tokens added or reused
- Build result (success/failure with errors if failed)
- Design decisions or approximations made
- Recommendation to run `/design-review <ViewName>` to verify accuracy
