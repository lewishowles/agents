---
name: project-continue
description: >
  Use this skill when starting, resuming, completing or handing off tracked work, or reaching a tool-call limit during it. Use project-plan-task to design or split the work.
---

# Project continue

## Start or resume

1. Use the selected task unless the human names another. If substantive work has no task, create one with `progress task add` before starting, include a `--file` for each path in scope, and use that record for work and handoff.
2. Reuse labelled task, handoff and Git status sections from the launch prompt when they match the task and checkout. If a section is absent or says `Missing:`, or names another task or checkout, use `progress task get <task-id> --json`, `progress context get --task <task-id> --json` or `git status --short` as appropriate.
3. Read the full handoff and any documents it links to. Respect instructions to leave other work alone. If the handoff points to completed work, follow the current records. If it disagrees with the records about active or pending work, ask the human to resolve the conflict. If `next_step` starts with `Ask the human first:`, ask the questions that later records have yet to answer, using their saved labels and wording, before doing the work. Drop answered questions from the next handoff. When the human resumes with `cont` after committing the chunk and reports no failure, treat its human-only checks as passed.
4. Before implementing or first dispatching a chunk, compare it with its unfinished siblings in the task record or `progress chunk list <task-id> --json`. Read the exact chunk record if its boundary is unclear. Resolve any overlap with `project-plan-task` before proceeding.

Use `project-plan-task` for a new task or chunk. A task still titled `Needs planning:` requires an approved plan before implementation. Before starting the first chunk, use `project-review-task` to review the chunk plan. Before starting any chunk, ask any open question saved on it and get any required implementation proposal approved. An approved active chunk can resume from its records.

Start a task with `progress task start <task-id>` and use the returned chunk state. If the task is already in progress and its next chunk is pending, use `progress chunk start <chunk-id>`. To keep the default task active while starting another, use `progress task start <task-id> --secondary` and refer to the secondary task by ID.

Before either start command, account for uncommitted changes under the global Git status rule. Use `--allow-dirty` only when every listed change is accounted for. If Git status cannot be read, report the failure to the human and never pass `--allow-dirty`.

## Record what changes

Update the task and chunk records when a decision changes the outcome, files, verification or risks. Update the chunk description when scope changes. Use `progress discovery add` for verified facts and `progress decision add` for agreed decisions. Record decisions, corrections or facts from the human before your next reply or dispatch.

Give each fact one home, on the release if it applies to the whole release or on the task where it matters. Propose a short `AGENTS.md` entry if a verified fact would change what most future sessions do.

Save what the next session needs before switching away from unfinished work, or promptly after an interruption if restarting would otherwise be costly or unsafe. Before saving any handoff, read [Save the handoff](references/finishing.md#save-the-handoff).

### Recording a reported failure

Before continuing or resetting, record the human-reported command, failing file or test, error and any relevant stack frame as a discovery. Save the `failed` check state in the handoff for the work that will fix it. If the failure comes up in a later session, fix it in the open chunk, add a fix chunk if the task is still open, or place a follow-up after a completed task.

## Progress commands

Use these forms first and use command-specific help for questions the list and any usage error leave open. Brackets mark optional arguments, `...` marks repeatable arguments, and every command accepts `--json`.

```text
progress next --json
progress task get <task-id> --json
progress task add --slug <slug> --title <title> --overview <text> --done-when <criterion>... [--file <path>...] [--area <area>...] [--depends-on <task-id>...] [--release <release-id>] [--verification <text>] [--split-rationale <text>]
progress task edit <task-id> [--overview <text>] [--done-when <criterion>...] [--file <path>...] [--area <area>...] [--verification <text>] [--split-rationale <text>] [--clear-files] [--clear-areas] [--clear-verification] [--clear-split-rationale]
progress task rename <task-id> "<title>"
progress task move <task-id> [--before <task-id> | --after <task-id>] [--release [<release-id>]]
progress task park <task-id> [--yes]
progress task start <task-id> [--secondary] [--allow-dirty]
progress task complete <task-id>...
progress chunk list <task-id> --json
progress chunk get <chunk-id> --json
progress chunk add --task <task-id> --title <title> --description <text> --review-question <question> [--position <n>]
progress chunk edit <chunk-id> [--description <text>] [--review-question <question>]
progress chunk rename <chunk-id> "<title>"
progress chunk start <chunk-id> [--allow-dirty]
progress chunk complete <chunk-id>...
progress discovery add (--task <task-id> | --release <release-id>) "<text>"
progress decision add (--task <task-id> | --release <release-id>) [--supersedes <decision-id>] "<text>"
progress context get --task <task-id> --json
progress context set --task <task-id> [--current-goal <text>] [--previous-step <text>] [--next-step <text>] [--standing-context <text>] [--verify-with <text>] [--stop-marker <text>]
```

- `context set` replaces the whole handoff and clears every omitted field.
- In `task edit`, supplying `--file`, `--done-when` or `--area` replaces that list. Repeat every entry you want to keep.

## Finishing work

1. Use passing checks that cover the final files, including any targeted checks that still apply. After later edits, rerun affected checks, including those affected by comments read by tooling or checked by the formatter or linter.
2. Read the chunk's `review_question` before completion. If it contains `Outside review:`, keep the chunk active until the human has received that review or declined it. Read [Outside review](references/finishing.md#outside-review) when you need to request that review or stop while it is pending.
3. Run `progress chunk complete <chunk-id>` as you present the work once every check agents can run now has passed on the final files and required independent review is settled. Human-only installs and checks, and checks that depend on them, do not delay completion.
4. Run `progress task complete <task-id>` when the whole task is finished, including a task with no separate chunks. This clears its handoff. Update release status or queue order if completion changes either. If the task is still open, [save the handoff](references/finishing.md#save-the-handoff) before presenting the chunk.

Read [Closing message](references/finishing.md#closing-message) before writing the closing message. The next chunk starts in a fresh session. Handle a failed check, correction or decision about the chunk just presented in this session without adding a chunk. Update the handoff if things changed, then close again.

At the tool-call limit, stop substantive work, leave unfinished records open and never skip or shorten independent review to fit. Read [finishing.md](references/finishing.md) and save the handoff, leaving undispatched checks for the next session. Opening the reference is part of closing, even at the limit. If unfinished work has no task, create and place one using the discovered-work rule in `project-plan-task` before saving. Record any results, feedback or answers received after the limit and update the next step before closing.
