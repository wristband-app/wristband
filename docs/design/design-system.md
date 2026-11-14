# Wristband Design System

> **v4 is defined in `.claude/skills/wristband-ui/`** (tokens.md, components.md, motion.md, accessibility.md). Those values supersede every `TBD` below. Once `wristband/wristband/Shared/Design/` exists, the code is authoritative.

Tokens are populated as design references are analyzed via `/implement-design`. Reference these tokens in SwiftUI rather than hardcoding values.

Implement in `wristband/wristband/Shared/Design/`.

---

## Colors

Implement in `Colors.swift` as `Color` extensions or a `ColorTokens` struct with `static` properties.

### Brand

| Token | Description | Light | Dark |
|-------|-------------|-------|------|
| `brand.primary` | Primary accent | TBD | TBD |
| `brand.secondary` | Secondary accent | TBD | TBD |

### Semantic

| Token | Description | Light | Dark |
|-------|-------------|-------|------|
| `background.primary` | Main screen background | TBD | TBD |
| `background.secondary` | Card and sheet background | TBD | TBD |
| `background.tertiary` | Grouped secondary surfaces | TBD | TBD |
| `text.primary` | Primary body text | TBD | TBD |
| `text.secondary` | Subtitles and supporting text | TBD | TBD |
| `text.tertiary` | Placeholders and captions | TBD | TBD |
| `interactive.default` | Buttons and tappable elements | TBD | TBD |
| `interactive.pressed` | Pressed state | TBD | TBD |
| `interactive.disabled` | Disabled elements | TBD | TBD |
| `destructive` | Destructive actions | TBD | TBD |
| `success` | Confirmation feedback | TBD | TBD |

---

## Typography

Implement in `Typography.swift` as `Font` extensions. All sizes must support Dynamic Type scaling.

| Style | Use Case | Size | Weight |
|-------|----------|------|--------|
| `display` | Hero text | TBD | TBD |
| `title.large` | Screen titles | TBD | TBD |
| `title.medium` | Section headers | TBD | TBD |
| `title.small` | Card titles | TBD | TBD |
| `body` | Primary body copy | TBD | TBD |
| `body.secondary` | Supporting body text | TBD | TBD |
| `caption` | Timestamps, metadata | TBD | TBD |
| `label` | Buttons, tabs, labels | TBD | TBD |

---

## Spacing

Implement as a `Spacing` enum or `CGFloat` constants in `Spacing.swift`.

| Token | Value |
|-------|-------|
| `spacing.xs` | TBD |
| `spacing.sm` | TBD |
| `spacing.md` | TBD |
| `spacing.lg` | TBD |
| `spacing.xl` | TBD |
| `spacing.xxl` | TBD |

---

## Corner Radius

| Token | Use Case | Value |
|-------|----------|-------|
| `radius.sm` | Tags, chips | TBD |
| `radius.md` | Cards | TBD |
| `radius.lg` | Sheets, modals | TBD |
| `radius.full` | Pills, avatars | TBD |

---

## Component Guidelines

### Buttons

TBD — primary, secondary, and destructive button styles.

### Event Card

TBD — the primary content unit. Expected to include: event image, title, artist/lineup, date, venue, and a ticket action.

### Navigation

TBD — tab bar items and navigation title conventions.

### Form Elements

TBD — text field, toggle, picker styles.

### Loading States

TBD — skeleton loaders vs. `ProgressView` spinner pattern.

### Empty States

TBD — illustration, message, and optional action button layout.

### Error States

TBD — inline error messages and full-screen error view pattern.
