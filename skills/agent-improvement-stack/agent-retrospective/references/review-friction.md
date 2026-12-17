# Review friction

Turns open friction entries into specific, minimal, human-reviewed amendments to `rules/` or `skills/`. Captured friction with no review step has no payoff, so this workflow closes that gap.

## Workflow

1. **List the open entries** — run `friction summary --json` (it reads the shared friction database, so the working directory does not matter). Each row has `ids`, `count`, `category`, `example` (the description) and `folders` (where it happened). Manual entries have one row each. The summary leaves out `check-fail` and `tool-error` entries, which step 3 covers. Do not inspect the database directly.
2. **Group the entries yourself** — put entries together when they share an underlying failure, even when their wording or category differs. Treat a group of 2 or more as a pattern, and keep the IDs of every entry in it. Split a group that covers several distinct mistakes until each one could be fixed by one small wording change.
3. **Check the failed checks and tool errors** — every review must also run `friction summary --category check-fail --json` and `friction summary --category tool-error --json`. Both can cover thousands of entries, so save the output to a scratch file and read it in parts with `jq`. `check-fail` rows hold one entry each, so group them yourself as in step 2. Treat them as verification debt unless the example shows repeated agent behaviour that existing guidance would not prevent. `tool-error` rows are already grouped by command family and error class, so start with the highest `count`. Use those groups to find where to look: the entries in one may have different causes. Read a sample with `friction list --id <id> --json` (repeat `--id` for each entry), and read every entry whose ID you include in a pattern.
4. **Check existing guidance and earlier fixes** — check whether guidance added since the entries were logged already prevents the problem. If so, propose closing them instead of amending again. `friction list --category <category> --json` includes closed entries, so use it to see whether a problem has come back after its earlier entries were closed. If it has, say so: the earlier amendment did not hold, and the proposal should account for why.
5. **Decide the fix's home** — if guidance applies every turn regardless of task, it belongs in `src/rules/global-rules.md`. If task-specific, it belongs in the relevant canonical `skills/<group>-stack/<name>/SKILL.md`.
6. **Propose a diff** — for each pattern, show exact before/after text change. State which file, why this warrants a rule rather than a one-off fix, what evidence supports it, and the IDs it covers.
7. **Never auto-apply** — this guide proposes; the user reviews and confirms before any file change. Human review is the write gate.
8. **List the IDs on each task** — when the user accepts a fix that needs a task, create it with `project-plan-task`. List the friction IDs it covers in the overview, and add closing them to the done-when criteria.
9. **Close the entries once the fix is done** — run `friction close <id> [<id> ...]` after the fix is in place and checked, before completing its task. Creating a task or accepting a proposal is not enough. Close only the IDs listed on the task, or the IDs the user approved when there is no task. Leave later repeats open, because they may show that the fix did not hold. Use `friction reopen <id> [<id> ...]` if an entry was closed by mistake.

## What makes a good amendment

- **Specific** — name the exact behaviour to change, not "be careful"
- **Minimal** — the smallest wording change preventing recurring failures. Don't restructure the section
- **Evidenced** — cite each pattern's category, entry IDs, and count
- **Placed correctly** — always-on guidance goes in `src/rules/`; task-specific guidance goes in the relevant canonical `skills/` folder

## Skip conditions

- there are no open entries, or none of them form a pattern: report that; don't force a proposal
- Recurring pattern already covered by existing guidance and agent simply didn't follow once: flag as possible one-off, not a guidance gap; suggest logging one more before amending. Stops applying at count ≥ 3: the guidance exists and is still being missed, so ask why rather than dismissing it. Is it ambiguous, scattered across files, or in the wrong place for when it's needed? Propose the fix that answers that; often clarifying or consolidating existing wording, not adding more.
