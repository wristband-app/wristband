# Accessibility

Required on every view. Reviewers treat a miss as a finding.

## Contrast: 4.5:1 minimum for all text and icons

Measured against the token values:

| Pair | Ratio | OK? |
|---|---|---|
| Ink on Paper | 18.37 | ✅ |
| White on Ink (friend wristband, ink button) | 18.37 | ✅ |
| Ink on any show colour | 5.54 or better | ✅ |
| Orange text `#C43507` on Paper | 5.44 | ✅ |
| Secondary on Paper | 5.03 | ✅ |
| Secondary on Fill | 4.58 | ✅ |
| Danger on Paper | 6.54 | ✅ |
| Ink on Orange `#E4410A` | 4.43 | ❌ |
| White on Orange `#E4410A` | 4.15 | ❌ |

**Decided (2026-11-14):** the Orange filled button uses a **white** label, as in the spec.
It is a known 4.15:1 exception; don't extend it to any other text.

## Dynamic Type up to AX5

- Every font is `relativeTo:` a text style (see tokens.md). No fixed sizes.
- Rows grow vertically; **never truncate at accessibility sizes**. Allow multi-line names
  (`.lineLimit(nil)`), use `ViewThatFits` or switch `HStack` → `VStack` when
  `dynamicTypeSize.isAccessibilitySize`.
- WristbandView heights are minimums, not fixed frames.
- Add an AX5 `#Preview` (`.environment(\.dynamicTypeSize, .accessibility5)`) for every row
  component.

## VoiceOver

- Every icon-only button has `.accessibilityLabel` (e.g. "+": "Search events").
- A wristband or row is one combined element with a full sentence label (see components.md).
- Decorative bits (rings, patterns, tiles) are hidden.
- Never rely on colour: "your" vs "friend's" is in the label, not never only colour.

## Rating

The rating control is an adjustable element:
`.accessibilityValue("\(score) out of 10")` + `.accessibilityAdjustableAction` for
increment/decrement. Each step fires `.selection` haptic.

## Reduce Transparency and Reduce Motion

- `accessibilityReduceTransparency`: materials become solid Paper.
- `accessibilityReduceMotion`: see motion.md (0.2s cross-fades).

## Targets

Minimum 44×44pt hit area. 36pt pills get padded hit areas (`.contentShape` + padding).
