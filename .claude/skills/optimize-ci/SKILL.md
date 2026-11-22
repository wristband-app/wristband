---
name: optimize-ci
description: Audit and speed up this repo's GitHub Actions CI while keeping full-suite confidence. Measures queue, setup and execution time per job from real runs, then optimizes against latency budgets in small PRs, with before and after numbers. Use for "optimize CI", "CI is slow", "audit CI", /optimize-ci.
---

# Optimize CI

Make CI as fast as possible while preserving confidence in the results. The target is end-to-end PR feedback under 1 minute at p50 and under 2 minutes at p95, measured from workflow queueing to the final required PR result.

## Repo context (read first)

- The stack is a native iOS app (Xcode, `xcodebuild`, Swift Testing), Supabase SQL migrations with `supabase/tests/rls_guard.sql`, and Deno edge functions in `supabase/functions/`. The workflows are `.github/workflows/ios.yml` (macOS) and `.github/workflows/supabase.yml` (Linux).
- This is a private repo. macOS runner minutes bill at 10x Linux. Check `PROGRESS.md` and `REVISIT.md` for the current CI budget decision (e.g. a `[skip ci]` policy) before triggering runs.
- The JavaScript and Bun tools listed below are candidates only. Verify that each one fits this stack before proposing it.

## Three standing rules

- The full suite must pass on the proposed merge result before anything reaches `main`. Use a merge queue where available. Test selection may shorten PR feedback only after the full-suite merge gate is verified. Until then, keep full-suite PR checks required.
- Surface failures. Fix flaky checks at the source. Do not mask failures with automatic retries, skipped tests, wider timeouts or `continue-on-error`.
- Preserve or improve existing validation. Keep required checks and lint coverage when switching tools. Only remove a test if evidence shows it is redundant and equivalent coverage remains. Preserve authorization, privacy, migration and concurrency tests.

## Audit first

Pull the last 150 CI runs, or all available runs if there are fewer.
- Report sample sizes.
- Split each job into queue time, setup time and execution time, at p50 and p95.
- Record total PR latency, runner minutes, cache hit rates where available, and current cost.
- Separate comparable PR runs from full-suite merge runs.
- Start with the biggest measured bottleneck.

## Optimize against these budgets

- **Queueing under 5 seconds.**
  - Evaluate Blacksmith runners and warm capacity if queueing is the bottleneck.
  - Cancel superseded runs for the same PR.
  - Keep merge-queue validation independent of PR cancellation.
- **Setup under 15 seconds.**
  - Evaluate preinstalled toolchains, a blobless checkout (`filter: blob:none`) where compatible, and caches seeded from `main`.
  - Target over 95% PR cache hits.
  - Benchmark caching `node_modules` against caching package downloads.
  - Key dependency caches by the lockfile, toolchain and platform as applicable.
- **Slowest required job under 35 seconds.**
  - Run lint, type checking, builds and tests concurrently where their dependencies allow.
  - Group small checks where it reduces setup cost and still reports every failure.
- **Lint and format checks under 1 second each.**
  - Evaluate `bun lint` and `bun fmt` if they exist in the chosen toolchain.
  - Preserve behaviour from the existing lint configuration, including `.oxlintrc.json` if present.
  - Run formatting in check mode in CI.
- **Type checking under 5 seconds.**
  - Evaluate `bun check` and TypeScript 7 if available and compatible.
  - Verify diagnostics against the current type checker before switching.
- **Tests under 30 seconds per shard.**
  - Evaluate `bun test` against the existing runner.
  - Verify compatibility with current Vitest imports, mocks, fixtures and coverage reporting before removing Vitest.
  - Verify isolation and state cleanup.
  - Where supported, use reproducible randomized test order and report the seed on failure.
- **Installs and scripts.**
  - Evaluate Bun for JavaScript dependencies and scripts.
  - Remove superseded tools or lockfiles only after validating CI and local workflows.
  - Pin exact versions for any canary you adopt.
- **Sharding.**
  - Benchmark bigger runners against adding shards before spending more.
  - Match workers to available cores, and give each database-backed shard its own disposable database.
  - Investigate files that take over 20 seconds.
  - Balance shards with timings from full runs, and verify the shard results collectively cover every expected test file.
- **Test quality.**
  - If proposing test removals, collect two weeks of evidence on which failures caught regressions and which exposed redundant assertions.
  - Document the evidence and preserved coverage before deleting anything.
  - That observation period should not block independent CI improvements.
- **PR test selection.**
  - List the inputs that force a full run, including changes to shared setup, dependency lockfiles, build configuration and uncertain dependency mappings.
  - Fall back to the full suite if selection cannot determine scope.
  - On a disposable branch, seed a failure outside the selected tests and verify that the full-suite merge gate catches it.
- **Local hooks under 9 seconds where practical.**
  - Evaluate `hk` hooks.
  - Pre-commit should format and lint staged files.
  - Pre-push should reuse the corresponding PR checks where they fit the local budget.
  - Measure both before making hooks mandatory.
- **Timing regressions.**
  - Once timings are stable, add budget enforcement that reports which phase exceeded its target.
  - Keep correctness checks required throughout.

The tools above are candidates. Verify they exist for the repo's pinned versions, and apply them only where the stack fits. Before each switch, run the old and new tools side by side, and document any missing checks, diagnostics or test behaviour. Keep the existing tool wherever parity is unproven.

## Delivery

- Use one small PR per independently reviewable change, with before-and-after measurements from comparable real runs.
- Do everything you can with existing repo access.
- Group anything that requires a new account, secret, billing increase or repo-admin change into one list, with the expected monthly cost and the decision needed.
- End with a table comparing before and after PR latency, full-suite latency, runner minutes and monthly cost.
  - Give sample sizes and label estimates.
  - Report any targets or merge protections you could not verify.
