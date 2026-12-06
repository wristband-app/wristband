# CLAUDE.md

@AGENTS.md

## Claude Code Notes

All shared project rules, build/test levels, architecture, design, and git/CI workflows live in `AGENTS.md`.

- **Issue shaping:** use `/grill-me`, `/to-spec`, `/to-tickets`, and `/wayfinder` in the main session.
- **CI optimization:** use `/optimize-ci` (`.claude/skills/optimize-ci/SKILL.md`).
- **Code review:** use one review pass per change. Don't stack `/code-review`, `/ponytail-review`, and `/ponytail-audit` on the same change (Matt Pocock's skill is `mattpocock-skills:code-review`).
- **Architecture graph:** read `graphify-out/GRAPH_REPORT.md` (or `graphify query "<question>"`) before planning a ticket, and refresh with `/graphify . --update` after merging. (`graphify-out/` is gitignored and machine-local.)
- **Model routing:** prefer Sonnet for implementation and testing, Opus for planning and review.
