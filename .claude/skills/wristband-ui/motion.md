# Motion and haptics

Define these once in `Shared/Design/Motion.swift` and `Haptics.swift`; views use the names.

## Springs

| Token | Animation | Use |
|---|---|---|
| `Motion.standard` | `.spring(response: 0.35, dampingFraction: 1.0)` | Default for everything |
| `Motion.flick` | `.spring(response: 0.3, dampingFraction: 0.8)` | Settling after a flick / swipe release (pass the gesture velocity) |
| `Motion.arrival` | `.spring(response: 0.4, dampingFraction: 0.8)` | The collected wristband landing, **once** per collect |
| `Motion.reduced` | `.easeInOut(duration: 0.2)` | Reduce Motion replacement (cross-fade) |
| Press | 100ms to scale 0.97 | Button touch-down |

## Rules

- **Start from the current on-screen value.** Use SwiftUI springs (which retarget
  in-flight) rather than keyframe/timed animations; never reset state to a start value first.
- **Interruptible.** A new gesture or state change must take over mid-animation. No
  `withAnimation` completion chains that lock input.
- **Leave the way you came.** An exit transition mirrors its entrance (same edge, same
  spring), e.g. `.transition(.move(edge: .bottom))` both ways, not a fade out.
- **Reduce Motion** (`@Environment(\.accessibilityReduceMotion)`): replace springs, scale
  and flights with `Motion.reduced` cross-fades (`.transition(.opacity)`). The arrival
  becomes a fade-in; the haptic still fires.
- No looping, decorative or attention-seeking animation.

## Haptics: exactly these, nothing else

| Moment | Feedback |
|---|---|
| The wristband lands (end of arrival) | `.success` (notification) |
| Each rating step | `.selection` |
| An Explore map pin is selected, or an Explore filter changes (type toggle or date pick, approved 2026-12-01; date picks 2026-12-02, #170), a map-search scope segment changes, or a quick chip changes a filter (F-SEARCH §4, #179) | `.selection` |
| A sheet is presented or a stack pushes | light impact |
| "I'm going" turns on in Explore's event detail (approved 2026-12-02) | light impact |
| A delete is committed (not when the confirm appears) | `.warning` (notification) |

Prefer `.sensoryFeedback(_:trigger:)` on the view that owns the state. Don't add haptics
for taps, toggles, errors or scrolling.
