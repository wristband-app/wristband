# Progress

This file is the resume point for a fresh session. Read it, then `ROADMAP.md`, then
start the next ticket under "Current ticket".

## Current feature

F0 Foundation.

## Current ticket

F0-02 typography-fonts (#4). `ContentView` currently hosts `TokenCatalogView` as a
scratch screen until F0-06 replaces it with the app shell.

## Ticket → GitHub issue

F0-01 #3 · F0-02 #4 · F0-03 #5 · F0-04 #6 · F0-05 #7 · F0-06 #8 · F0-07 #9 · F0-08 #10 ·
F0-09 #11 · F1-01 #12 · F1-02 #13 · F1-03 #14 · F1-04 #15 · F1-05 #16 · F2-01 #17 ·
F2-02 #18 · F2-03 #19 · F2-04 #20 · F3-01 #21 · F4-01 #22 · F4-02 #23 · F4-03 #24 ·
F4-04 #25 · F5-01 #26 · F5-02 #27 · F6-01 #28 · F7-01 #29 · F7-02 #30 · F7-03 #31 ·
F7-04 #32 · F7-05 #33 · F8-01 #34

## Done

- **F0-01 design-tokens** (#3), 2026-11-14. 10 asset-catalog colours (`Color.wbOrange`
  etc. come from Xcode's generated asset symbols, not a hand-written extension),
  `Spacing`, `Radius`, `TokenCatalogView`, app locked to light. 27/27 unit tests pass;
  light lock verified on the simulator in Dark Appearance. Reviewer APPROVED with
  minor follow-ups: delete or rename the comments-only `Color+Tokens.swift`; use
  `swiftName` instead of `UUID()` ids in `TokenCatalogView`; add a test for the
  light lock. `wbBandOrange` = `#E8470E` (V4System draws bands in `#E4410A`): ask the
  user at the F0 checkpoint.

## Decisions (fixed)

- **2026-11-14 — Tracker: GitHub Issues** in `jordanantonio/wristband`. Planner
  drafts tickets; user publishes them after approval.
- **2026-11-14 — MVP auth is Sign in with Apple only.** F1 ships A00 Splash, A04
  Welcome (Apple button only, no Google / email), A09 Username, and sign out. Email
  auth screens A05–A08 move to F10. Intro slides A01–A03 move to F9.
- **2026-11-14 — Supabase migrations are verified in GitHub Actions CI** using the
  Supabase CLI, not locally. No Docker on the dev machine. A hosted Supabase
  project holds dev data; keys live only in an untracked `.xcconfig` or
  environment, never in git.
- **2026-11-14 — Every table ships RLS policies in the same migration that
  creates it.** CI fails the migration job if an RLS policy is missing.
- **2026-11-14 — New third-party dependencies need user approval.** Any proposed
  dependency is listed under Open questions first.
- **2026-11-14 — Feature order is fixed**: F0 Foundation · F1 Auth · F2 Events
  and search · F3 Event detail · F4 Log and collect · F5 Profile, wristbands,
  wristband detail · F6 Lineup · F7 Social · F8 Share to story · F9 Rest of
  onboarding · F10 Settings, account, delete · F11 Tours, festivals, artist page,
  filters, imports · F12 States, accessibility pass, polish. MVP = F0–F8.
- **2026-11-14 — Collectible is always called a wristband**, never "ticket",
  "stub", "badge" or "card" in UI, code, identifiers or comments. "Ticket" is
  reserved for a real Ticketmaster order. The file `V4Ticket.dc.html` is the
  Wristband detail screen; filename is historical.

- **2026-11-14 — Roadmap and the 32 MVP tickets approved by the user** as written in
  `ROADMAP.md`. F2-01 already uses a hand-seeded events table. **Open, ask at the F0
  checkpoint:** three tickets still contain work the proposed scope cuts would remove:
  F3-01 (matched-geometry hero), F5-02 (photos grid), F8-01 (three Share layouts).
- **2026-11-14 — `supabase-swift` approved by the user** for F0-08 onward.
- **2026-11-14 — The HTML spec wins over the wristband-ui skill** on any value
  difference (user confirmed): floating pill tab bar + separate orange `+`; white label
  on the orange button (accepted 4.15:1 exception); missing tokens get added (SemiBold
  600, `.wbRowTitle`, `.wbHeroDay`, `.wbMeta`, avatar pastels); Ticketmaster blue only
  on the import row. The skill has been updated to match. Resolves conflicts 1, 2, 5–8, 10.
- **2026-11-14 — MVP is light mode only** (user confirmed); dark values are chosen in
  F12. Resolves conflict 3.
- **2026-11-14 — Until F0-09 (CI) merges, PRs may be squash-merged when the local
  simulator build + `wristbandTests` pass and the reviewer approves** (user confirmed).
  From F0-09 onward, GitHub Actions must be green too.

## Build loop (Phase 2)

For each ticket, one at a time, first unblocked ticket in roadmap order:
1. `git checkout main && git pull`, then `git checkout -b feat/<feature>-<short-ticket-name>`.
2. Run `/dev` on the ticket (`.claude/skills/dev/SKILL.md`), following it exactly.
3. Gates before a PR: xcodebuild build + `wristbandTests` on a simulator; previews
   compile; Supabase migrations pass with RLS on every new table; acceptance criteria
   met; reviewer APPROVED.
4. Small conventional commits, push, `gh pr create` linking the issue (`Closes #N`) with
   what changed and simulator screenshot(s) next to the spec file name.
5. Squash-merge only per the merge decision above; delete the branch; pull main. If main
   moved, rebase and re-run checks first.
6. Update this file and close the issue.
7. Last ticket of a feature: run its demo script and tag `v0.F<n>`. Stop for the user
   after F0, F4 and F8.

Stop and ask the user when a check fails 3 times on one ticket, the spec is ambiguous, a
secret is missing, a destructive DB change or new dependency is needed, or a decision is
the user's.

## Open questions

Each item below needs the user to make a call before the ticket that depends on it
can be spec'd or merged.

### Proposed dependencies (user approval required)

- **supabase-swift** (MIT, Apple-Swift package by Supabase, Inc.) for Auth, data
  and Storage. Blocks F0-08 onward. Alternative: write a thin URLSession client,
  which is not recommended for a one-week MVP.
- **AuthenticationServices** (Apple framework) for Sign in with Apple. No approval
  needed — it is Apple's own SDK.

### API keys and credentials needed

- **Supabase URL + anon key** for the hosted dev project. Store in an untracked
  `wristband/Config.xcconfig` + `Info.plist` lookup. Needed before F0-08.
- **Apple developer setup for Sign in with Apple**: an App ID with the Sign in
  with Apple capability, a Service ID with return URLs pointing at the Supabase
  callback, a Key with Sign in with Apple enabled, and the resulting `*.p8` added
  to Supabase Auth → Providers → Apple. Needed before F1-03.
- **Ticketmaster Developer API key** (Consumer Key / OAuth). Not needed for F2
  MVP (manual seed), but blocks F11 real import.
- **JamBase API key / contact.** Not needed for F2 MVP; blocks F11 import.

### Spec-vs-skill conflicts (the HTML spec disagrees with `.claude/skills/wristband-ui/`)

1. **Tab bar shape.** `components.md` says "`TabView` with three tabs". Every
   relevant screen (`V4Home`, `V4Profile`, `V4Lineup`, `V4States`) shows a
   **floating pill** (64pt tall, 32pt radius, 16pt side inset, on `.ultraThinMaterial`)
   with the orange `+` as a sibling floating circle. These render differently.
   Which is the source of truth for F0-06?
2. **Orange button label colour.** `V4System.dc.html` and the whole screen set
   show the Orange filled button with a **white** label (e.g. "I was there").
   `accessibility.md` flags white-on-`#E4410A` as 4.15:1 and ink as 4.43:1, both
   under 4.5:1 for 16pt Bold. The skill marks this as an open item and says not
   to pick one silently. The spec has already picked white. Confirm or change?
3. **Dark tokens.** `tokens.md` lists `wbOrange`, `wbBandOrange`, `wbInk`,
   `wbSecondary`, `wbOrangeText`, `wbDanger` as TBD for Dark. Secondary `#6E6E7A`
   on Night is 3.83:1, Orange text `#C43507` on Night is 3.54:1 — both fail. Does
   F12 pick lighter dark values, or does F0-01 flag them with a runtime warning
   and keep light-only for MVP?
4. **"Secondary" contrast claim.** `V4System` says 4.9:1 on paper; `accessibility.md`
   says 5.03:1. Which is authoritative in docs?
5. **Hero wristband day digit size.** The spec sets the hero day to 30pt. The
   skill says "Title or Display for hero" — Title is 20, Display is 44, neither
   matches. Add a new token or pick one?
6. **Plus Jakarta Sans weight 600.** The spec uses 600 for metadata, counts, and
   wristband venue subtitles. The type table in `tokens.md` only lists weights
   500 / 700 / 800. Should 600 be added to the table, or should these elements
   fold into Medium (500) or Bold (700)?
7. **Row wristband name tracking.** The spec uses 14/0.3 on row wristbands; the
   closest token (`.wbHeadline`) is 16/0 and a Dynamic Type `.headline`-relative.
   Add a `.wbRowTitle` token or re-map?
8. **Ticketmaster blue `#026CDF` on Profile.** The Profile import row uses the
   Ticketmaster brand blue. The skill says the palette is white, ink and one
   orange. Is this one allowed exception, or does the brand row re-skin?
9. **Reveal glow + "#N show of M" callout.** The Reveal shortcut requires Lineup
   ranking. Ship Reveal without the callout until F6 is in, or re-order?
10. **Avatar backgrounds.** The spec uses soft pastels per initials
    (`#FFE3D6` / `#E3E8FF` / `#DDF5EC` / `#F3E3FF`). The skill palette does not
    include them. Add avatar palette tokens or hash initials to one of the
    existing colours?
11. **Reduce-motion active state.** The HTML spec fallback uses `opacity: 0.7`
    on pressed under Reduce Motion; the skill says never use opacity for
    disabled. For press, is `opacity: 0.7` OK or should Reduce Motion drop the
    press feedback entirely (what `motion.md` says)?

### Spec ambiguities

12. **`V4Delete.dc.html` has the wrong heading** — it reads "Email and
    password" (copied from `V4Account.dc.html`). What is the correct Delete
    account heading?
13. **`V4EditProfile.dc.html`** is minimal (no large title in the usual place).
    Can you confirm the headline and fields?
14. **Ticketmaster import on Profile.** The HTML shows an idle / found / done
    three-state button but no real flow. For MVP F2, is "Coming soon" enough?
15. **Wristband serial number.** Hero shows "NO. 0024". Is this per-user
    (increments per collect for that user) or global? If per-user, confirm the
    display starts at 0001 for a new account.
16. **Visibility `.friends` vs `.everyone`.** How does "Everyone" surface in
    Feed for non-followers? Is there a public discover view?
17. **Request-this-show follow-through.** The tile says "we'll add it from our
    sources, usually within a day" — is that a manual review by an admin, or an
    automatic enqueue to the next Ticketmaster fetch?
18. **Photos on a wristband.** The Log sheet supports up to 6 photos. Do they
    upload on Collect (blocking) or lazily after?
19. **Wristband colour options** (`BandColour.dc.html`) — orange-only for MVP
    per the README, confirm this is final.
20. **Edge-swipe back.** The V4Motion table expects back-swipe to drag the hero
    header back into its originating row at 1:1. `NavigationStack` ships with
    system back-swipe; do you want the custom matched-geometry treatment in
    MVP F3, or is the standard pop enough?

### CI and runner questions

- **macOS GitHub-hosted runner cost on a private repo** — `macos-latest` is
  billed at 10× the Linux rate. Is the repo public, or do we have a billing
  allowance? If costs are a worry, we can run the iOS job only on PRs touching
  `wristband/**` paths and skip on docs-only commits.
- **Xcode 26.4 availability on hosted runners.** `macos-15` runners include
  Xcode 16 as of mid-2025; 26.4 may need manual install via `xcode-select` +
  `xcodes` CLI. Confirm which runner image and `DEVELOPER_DIR` to use, or self-
  hosted on the dev Mac.

### Scope: realistic in one week?

F0–F8 across two developers in one week is tight. If we want a demo at end of
week, these cuts stay inside the goal but trade polish for shipping:

- **F2 "real" Ticketmaster + JamBase imports** — defer to F11. For MVP, Search
  queries Supabase against a hand-seeded events table.
- **F6 Lineup** — ship as a flat ranked list; defer the interactive `V4LabDeck`
  prototype to F12.
- **F7 feed counts** — show likes / comments as read-only numbers only; writing
  them lands later.
- **F8 Share-to-story** — ship with one layout (full event hero), defer the 3-up
  picker to F11.
- **F4 photos on wristbands** — defer the picker + upload to F11; Collect
  without photos works end-to-end.
- **F3 matched-geometry hero** — ship with a standard push; defer custom
  transitions to F12.

If the user wants true 1-week coverage, I recommend the above six cuts; the
remaining tickets fit a reasonable two-developer pace.

## Blockers

None right now. The first unblockable question is dependency approval for
`supabase-swift` (blocks F0-08), followed by Supabase + Apple credentials
(blocks F1-03). F0-01..06 can all start today without those.
