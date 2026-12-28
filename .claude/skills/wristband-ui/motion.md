# Motion and haptics

Define these once in `Shared/Design/Motion.swift` and `Haptics.swift`; views use the names.

## Springs

| Token | Animation | Use |
|---|---|---|
| `Motion.standard` | `.spring(response: 0.35, dampingFraction: 1.0)` | Default for everything |
| `Motion.flick` | `.spring(response: 0.3, dampingFraction: 0.8)` | Settling after a flick / swipe release (pass the gesture velocity) |
| `Motion.arrival` | `.spring(response: 0.4, dampingFraction: 0.8)` | Something arriving: the collected wristband, tower bands, the podium, Versus posters. Once per appearance |
| `Motion.reduced` | `.easeInOut(duration: 0.2)` | Reduce Motion replacement (cross-fade) |
| `Motion.skeleton` | `.easeInOut(duration: 0.8)` | The pulse of loading placeholders (`.wbSkeleton`) |
| Press | 100ms to scale 0.97 | Button touch-down |

## Small moments (v8)

The app should feel alive, and every one of these answers something the user did or shows something
arriving once. Reuse them before inventing another.

- Tower bands drop in one by one (`WristbandTower(dropsIn:)`), and the new band lands last on Collected.
- The wristband swings when its page opens and when you tap it.
- The podium rises third, second, first. Versus posters slide in, then the pick leans and the other steps back.
- The rating number tilts further right the better the score.
- Numbers roll (`.contentTransition(.numericText())`); filters and pins move with `Motion.standard`.
- Bands under a finger press to 0.97.

## Rules

- **Start from the current on-screen value.** Use SwiftUI springs (which retarget
  in-flight) rather than timed animations; keyframes only for a one-shot flourish such as the band's swing. Never reset state to a start value first.
- **Interruptible.** A new gesture or state change must take over mid-animation. No
  `withAnimation` completion chains that lock input.
- **Leave the way you came.** An exit transition mirrors its entrance (same edge, same
  spring), e.g. `.transition(.move(edge: .bottom))` both ways, not a fade out.
- **Reduce Motion** (`@Environment(\.accessibilityReduceMotion)`): replace springs, scale
  and flights with `Motion.reduced` cross-fades (`.transition(.opacity)`). The arrival
  becomes a fade-in; the haptic still fires. `.wbAnimation` only swaps the curve, so use
  `.wbMotionScale`, `.wbMotionRotation` and `.transition(.wbPop(_:))`, which drop the movement itself.
- No looping, decorative or attention-seeking animation. The one loop is the loading pulse, still under Reduce Motion.

## Haptics: exactly these, nothing else

| Moment | Feedback |
|---|---|
| The wristband lands (end of arrival), including each show tapped on the last onboarding step | `.success` (notification) |
| Each rating step | `.selection` |
| An Explore map pin is selected, or an Explore filter changes (type toggle or date pick, approved 2026-12-01; date picks 2026-12-02, #170), a map-search scope segment changes, or a quick chip changes a filter (F-SEARCH §4, #179); picking an artist, a city, who you went with, a Versus poster or a share layout; liking a post | `.selection` |
| A sheet is presented or a stack pushes | light impact |
| "I'm going" turns on in Explore's event detail (approved 2026-12-02) | light impact |
| A delete is committed (not when the confirm appears) | `.warning` (notification) |

Prefer `.sensoryFeedback(_:trigger:)` on the view that owns the state. Don't add haptics
for taps, toggles, errors or scrolling.
