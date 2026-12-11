---
name: project-continue
description: >
  Use this skill when starting or resuming tracked work, completing a progress chunk or task, closing or handing off a session, or reaching a tool-call checkpoint during tracked work. Covers progress task, chunk, decision, discovery, and handoff records.
---

# Project continue

Start, resume, complete, and hand off work using the `progress` CLI records, with optional root-level `PROGRESS.md` freeform prose when present.

## Progress records

The `progress` CLI stores the current project, release, task, chunk, discovery, decision, and handoff records. At startup, find the selected task: the task the launch prompt names, otherwise the task `progress next --json` returns. Use `progress context get --task <task-id> --json` when the selected task's handoff needs more detail. If `progress next` returns no task, read the project-level context with `progress context get --json` unless the launch prompt's `Project handoff:` section holds it. Before an HCOM Orchestrator dispatches substantive work without a task, create one with `progress task add --slug <slug> --title <title> --overview <overview> --done-when <criterion> --file <path>`, repeating `--file` for each path in scope, and use its task-scoped handoff.

Represent each implementation unit as a chunk. Do not infer completion from Git state.

`PROGRESS.md`, when present, is optional root-level freeform backlog prose. Do not use it as a fallback for task, chunk, queue, roadmap, archive, release, discovery, decision, or handoff state. If the `progress` project binding is missing or uninitialised, report the explicit error, inspect `AGENTS.md`, package scripts, ordinary docs, and `agent-run list --json` for safe local context, and ask the user to initialise or install `progress` before writing progress records. Use the full task and chunk contract for the selected task.

## Command syntax

Run `progress commands` once per session to confirm the full command list; run `progress <noun> <action> --help` only when that still leaves a flag unclear. A usage error prints the command's usage, so read that output instead of running `--help` to recover. Common commands have stable signatures:

```sh
progress next --json                              # session start when the launch prompt names no task
progress task start <task_id>                     # also starts the first pending chunk when one exists
progress task complete <task_id>                  # when no pending or active chunks remain
progress chunk list <task-id-or-slug>
progress chunk get <chunk-id>
progress chunk get <task-id-or-slug> position-N   # N is the 1-based listed position
progress chunk start <chunk_id>                   # when no chunk is active and a pending chunk should start
progress chunk complete <chunk_id>
progress discovery add (--release <release_id> | --task <task_id>) '<body>'  # body is positional, not --body
progress decision add (--release <release_id> | --task <task_id>) '<body>'   # body is positional; --supersedes <note_id> optional
progress context get --task <task-id> --json
```

`--json` and `--database <path>` are accepted on every command.

**`progress next` selects the current item; it does not validate its scope.** Before resumed or delegated implementation begins, compare the active chunk with its incomplete siblings and stop if it overlaps or subsumes later work.

## Project facts

Read `<project-root>/AGENTS.md`, ordinary docs, and `agent-run list --json` during startup. Treat AGENTS.md as the source for durable project facts and gotchas, ordinary docs as the source for usage, and agent-run as the source for project commands and manual-only rules.

If agent-run has no registrations, inspect package scripts and use `agent-run detect --json` to preview likely commands before registering them.

Keep progress state in the CLI records. Use `agent-run run <name> --json` for registered checks and `agent-run run --json -- <argv>` for a one-off command.

## HCOM orchestration

When acting as an HCOM Orchestrator, use `hcom list -v` only to identify a same-repository Scout. Use the task handoff, project handoff, and Git status supplied in the launch prompt when their labelled sections are present and do not say `Missing:`; read a missing fact yourself. Ask Scout for factual resume receipts still needed, including the chunk list and any outstanding peer reports. Wait for the Scout's terminal report before deciding and presenting the next task.

Apart from the direct actions the Orchestrator role allows, do not inspect source, task state, Git state, peer transcripts, or CLI syntax directly to reconstruct the session. The Scout reports remaining facts; the Orchestrator keeps the decision and human-facing handoff.

On continuation, and before the active chunk is delegated for the first time, obtain `progress chunk list <task-id> --json`. An HCOM Orchestrator includes this check in the Scout's bounded resume request instead of running it directly. Review the active chunk and every incomplete sibling using the returned position, title, description, and status. Use `progress chunk get <chunk-id> --json` only when that metadata leaves a boundary vague or suggests an overlap. If the active chunk includes work assigned to a later incomplete sibling, stop before implementation or delegation and narrow or replace it through `project-plan-task`.

## Workflow

1. **Read** — `progress context get --task <task-id> --json` first (an HCOM Orchestrator follows Session startup for this read); stop unless the next step is unclear or the task needs deeper context
2. **Compact** — repair stale or missing handoff context; remove duplicate notes and obsolete TODOs; compress completed sub-tasks to one line
3. **Verify** — spot-check recently-completed work landed
4. **Reorient** — confirm active work still fits; move to upcoming if priorities changed
5. **Present** — digest the active task record into the confirmed contract, current repository state, intended files, verification, and unknowns; the user should not need to look up another source. Apply the `project-plan-task` review-size gate to the active chunk. If the active chunk exceeds one primary review question or the soft ceiling of three substantive files, propose smaller chunks and wait for confirmation before implementation. When the `project-plan-task` three-chunk limit is reached, propose the smaller plan it describes instead of the next chunk. Wait for confirmation before editing when the task has material API, behaviour, or interpretation decisions
6. **Complete the chunk plan** — compare the task contract and current discussion with its chunk records. If they reveal additional known chunk boundaries, add or update every known chunk in the same pass before implementation or delegation. Check the split rationale on every pass, not only when the boundaries change: write one if the task has none, and update its reasons when they do. Give every added or narrowed chunk a review question, and split any chunk whose question joins two separate concerns. If the task has no chunks yet, plan them with `project-plan-task`. Apply the `project-plan-task` criteria for marking milestone chunks for outside review. Before the task's first chunk starts, review every chunk with `project-review-task` and fix any that fail. Do not defer a known chunk until dispatch
7. **Switch tasks** — before starting other work while a task is unfinished, save any restart-critical handoff with `progress context set --task <its-id>`. Start the other task with `progress task start <task-id>`; add `--secondary` only when another task is already the default in-progress task. `progress next` still returns the default task, so use the secondary task's ID explicitly while working on it
8. **Continue** — work through the confirmed task; record verified discoveries and decisions at handoff with `progress discovery add` and `progress decision add`, giving `--task` or `--release` and the note text as a quoted argument, as Command syntax shows. Start chunks this way:
   - If the task has no planned chunks, plan them first. For a task not yet started, `progress task start <task-id>` then starts the first one; for a task already in progress, start it with `progress chunk start <chunk-id>`.
   - `progress task start <task-id>` also starts the task's first pending chunk when one exists. Read the resulting state from the start output or `progress chunk list <task-id>` before running any chunk command.
   - For a resumed task, use its active chunk without starting it again.
   - When no chunk is active and the next pending chunk should start, use `progress chunk start <chunk-id>`.

   When implementation and verification are done, complete the chunk record and present the work for review (changed files, verification, suggested commit message), then stop. Do not wait for the user to accept before completing the record, and do not implement the next chunk in the same pass unless the user asked for all of them

9. **Wrap up** — complete the chunk record as you present it; if it was the last chunk, complete the task, which clears its handoff automatically; otherwise refresh the handoff only if a fresh session needs facts the records cannot supply

## Session startup

Read only enough to orient. Stale sessions (5+ min idle) restart from scratch.

- Read the handoff from `progress context get --task <task-id> --json`, including `current_goal`, `previous_step`, `next_step`, `standing_context`, `verify_with`, and `stop_marker`. An HCOM Orchestrator uses `Task handoff for <task-id>:` in the launch prompt instead, and reads it only if that section is absent or says `Missing: the task handoff could not be read.`
- An HCOM Orchestrator also uses `Project handoff:` in the launch prompt, and reads `progress context get --json` without `--task` only if that section is absent or says `Missing: the project handoff could not be read.` If either handoff's `next_step` starts with `Ask the human first:`, ask those items first in the first human-facing reply, keeping their saved labels and wording, before other work. Once they are answered, remove them by rewriting all six handoff fields and keeping the values still needed, because `progress context set` clears any field it is not given.
- Read the whole handoff before acting, including any handoff document it links to. Leave alone any change it says not to touch, and don't count that change as part of the task.
- Verify the active task and chunk records before starting: the CLI status is the source of truth. If the task record says `done` but accepted chunks remain incomplete, complete the chunk records and task through the CLI, then update release and queue state.
- Check the handoff against the active records and worktree before following it. Treat current evidence as fresher. If the handoff's referenced task or chunk shows `done`/`completed` in the CLI records, the handoff is stale: silently prefer the selected task's current records and proceed, without asking the user to reconcile it. Surface a conflict to the user only when the handoff points at work the CLI still shows active or pending and disagrees with the selected task's records.
- Read active task, chunk, discovery, and decision details only when needed
- Skip completed tasks and old records unless the current task depends on their history
- Run `git status --short` before editing to avoid overwriting work the user has not handled. An HCOM Orchestrator uses `Git status for <working_directory>:` in the launch prompt when it names the current checkout and reports status or `Clean checkout (no changes).`; run the command if that section is absent or says `Missing: Git status could not be read.` `progress task start` and `progress chunk start` refuse to start over uncommitted changes; the global rules say when `--allow-dirty` is allowed. Do not put Git status in `PROGRESS.md`, or use it to infer task completion. Branch creation or switching is not part of task setup unless the user requests it.
- Read `AGENTS.md`, ordinary docs, and agent-run registrations before running local commands
- Surface any open question recorded on a chunk before starting that chunk, and ask it rather than quietly adopting its recommended default
- If the next task's title starts with `Needs planning:`, plan it through `project-plan-task` and get the user's approval before any implementation or delegation. Never hand it to an Implementer as it is
- Verify incomplete tasks and chunks still fit the current scope

## Starting the next task

When user signals readiness ("next please", "let's continue", "what's next") without naming work:

Use `progress next --json` to choose the task. It skips parked tasks, so a parked task is worked on only when the human names it. Do not offer tasks as choices or ask which one to start unless a concrete blocker, dependency conflict, or explicit user request requires reordering.

1. **Name the task** — one sentence: what and where in the plan
2. **Explain why** — one or two sentences: what it unlocks or why it's next
3. **Summarise the contract** — include the task record's public behaviour, files, acceptance criteria, and verification in plain language
4. **Flag unknowns** — name key questions or decisions before starting
5. **Wait for confirmation** — do not start until user agrees (applies at all verbosity levels)

Keep outline short: 3–5 sentences. Give enough context to redirect without a full plan.

Use this flow for any readiness signal that is not resuming an already-active chunk, such as a new session or a mid-session "what's next" after the previous task closed. When an active chunk is already in progress, resume it directly instead of re-presenting the contract.

## Resuming delegated work

If the previous session used subagent delegation:

- Check which delegated tasks were implemented and which still need review
- Unreviewed subagent output needs the review gate (inspect against acceptance criteria) before continuing
- Do not assume subagent output is correct — verify before handing it back to the user
- Do not begin the next implementation chunk in the same pass. Complete the current chunk record, present it, and stop; the next chunk starts in a fresh session
- If delegation is no longer appropriate (remaining tasks are interdependent or small), switch back to sequential chunked work

## During the session

- Keep discoveries and decisions in mind as the session runs; add them once at the handoff update with `progress discovery add` / `progress decision add`, giving `--task` or `--release` and the note text as a quoted argument, as Command syntax shows, not as separate edits while work is ongoing
- Exception: a durable interruption — material scope change, blocker, or user decision that changes the next session's safe action — is worth recording immediately, since it prevents a future session from repeating costly investigation
- Treat the active task record as a prospective execution contract, not a session log. Change it through the progress CLI only when a material decision changes its outcome, affected files, verification, status, or risk.
- Keep investigation notes, failed attempts, command output, reviewer receipts, and completion recaps out of the task record. Put only the latest result needed to resume in the compact progress handoff; keep durable discoveries and decisions in their CLI records.
- Update "files likely to change" if the scope shifts
- If a task reveals unexpected complexity, add a risk entry before continuing

## Finishing work

Finishing work includes completing the progress CLI records and settling the handoff context. Do not leave either to the next session.

Make one Edit/Write call covering every section below, not a separate call per bullet.

Record every required check in `verify_with` with its exact command, one state, and a run reference (`none` when it has not run). The five states are:

- `passed on the final files`: the check passed after the last relevant edit; include the passing run reference, or `reported by the human` when the human reports that a human-only check passed
- `failed`: the latest run failed; include its run reference, or `reported by the human` when the human reports a human-only check failed
- `out of date after later edits`: a later relevant edit invalidated the last run; include that run reference
- `not run`: no run has happened; use `none` as the run reference
- `waiting on the human`: the check is human-only and its result has not been reported; use `none` as the run reference

Never treat an unrun or waiting check as passed. Keep passed checks in the handoff when a handoff is needed, so the next session can distinguish them from checks that never ran.

When the human reports a failed check, record it before continuing or resetting. Add a discovery on the task with the command, the failing file or test, and the error, plus the relevant stack frame if supplied. Decide where it is fixed: fix it in the active chunk when that chunk is still open, add a fix chunk when the chunk is done but the task is open, or create a follow-up task directly after a completed task, because progress has no reopen command. Set the check to `failed` in the handoff of the task that will fix it, with its run reference or `reported by the human`.

- Keep implementation detail in the progress chunk records.
- When implementation and verification for a chunk are done, complete it with `progress chunk complete <chunk-id>` as you present the work. Do not wait for the user to reply first, and do not treat this as a commit: the diff and suggested commit message still go to the user for review. An HCOM Orchestrator at a commit point completes the chunk only when every agent-runnable check passed on the final files; human-only checks may remain `waiting on the human`. A chunk whose review question carries `Outside review:` stays active until the human has had the outside review or declined it, under the outside-review rule in the HCOM Orchestrator role. At a tool-call limit the chunk stays active under the stopping-point rule in `teams/hcom/roles/orchestrator.md`.
- If another chunk remains, refresh the compact handoff with `progress context set --task <task-id>` only when a fresh session would otherwise lack something it needs, such as a decision or constraint not already in the chunk contract or the discovery and decision records. If it needs nothing, clear that task's handoff with `progress context set --task <task-id>` and no fields.
- If that was the last chunk and no pending or active chunks remain, complete the task with `progress task complete <task-id>`, which clears its handoff automatically. `progress next` is the correct source once nothing is active. Update release and queue state through `progress release` and `progress task move` as needed. Do not archive completion in `PROGRESS.md`.
- A whole task finished in one pass with no separate chunks follows the same rule: complete the task as you present the work.
- If the user comes back with changes, make them in the same session as part of getting that chunk right; do not open a new chunk for routine corrections. Reopen the task only for a genuine change of structure, which is rare.
- When you do refresh the handoff mid-task: set `previous_step` to the last state change; set `next_step` to short numbered steps, one per line, beginning with the first concrete follow-up action; put unrecoverable task constraints in `standing_context`, every required check with its state, command and run reference in `verify_with`, and any interruption or in-flight command and its known state in `stop_marker`.
- Update release status and queue order through `progress release` and `progress task move` when a release's last task lands as done
- If nothing remains for the current goal while the task is unfinished, clear its handoff with `progress context set --task <task-id>` and no fields rather than leaving stale TODOs in it
- Compact now if the project keeps root-level `PROGRESS.md` prose and it has grown significantly; current context makes it cheaper

Before settling the handoff, distil what was learned: add verified facts with `progress discovery add (--release <release_id> | --task <task_id>) "<note>"`, choices with `progress decision add (--release <release_id> | --task <task_id>) "<note>"`. Give each note exactly one owner: the release when every task in it shares the fact, otherwise the task. Record failed approaches in the task record only when they will help future work. Add only what isn't already captured. If the work produced a verified, durable fact that applies to most future sessions and changes the agent's default action, propose the smallest `AGENTS.md` entry with the fact, scope, required action, and evidence; promote it after approval. Keep feature-specific, temporary, or unproven findings in the task record or focused documentation instead.

The progress decision and discovery records are not a permanent log. Remove an entry when it is promoted to `AGENTS.md` or becomes moot because it is superseded, already visible in shipped code, docs, or metadata, or resolved by a decision recorded elsewhere. Sweep these records during compaction, not only when the task that produced an entry closes; a growing, unpruned list means the sweep was skipped, not that the project has many active decisions.

When an HCOM Orchestrator closes mid-task, use `progress context set --task <task-id>` only if a fresh session needs facts that the selected task and chunk records, the recorded discoveries and decisions, and the worktree cannot supply. Otherwise clear that task's handoff with `progress context set --task <task-id>` and no fields. Supply all six fields when setting it: `--current-goal`, `--previous-step`, `--next-step`, `--standing-context`, `--verify-with`, and `--stop-marker`; omitted fields are cleared. Keep each field to restart-critical facts, including the required check records in `verify_with`. Omit implementation and changed-path inventories; repeated task contracts; recoverability or reset advice; and all current-team details, including agent names, roles, models, assignments, status, and availability. Do not imply that `progress context set` retrieves the fields. If unfinished work has no task at a tool-call limit or commit point, create a task for the remaining work, place it using the discovered-work rule in `project-plan-task`, and save the handoff there. Before writing a handoff, read the existing handoff with `progress context get --json` for project-level context or `progress context get --task <task-id> --json` for task context; never replace one that belongs to other work. At the Orchestrator's own tool-call limit or a commit point, use the stopping-point rule in `teams/hcom/roles/orchestrator.md` for the handoff, chunk status, and human response.

After settling the handoff, do not print or paraphrase its fields, except for the saved questions required by the HCOM Orchestrator stopping-point rule. Outside an HCOM Orchestrator stopping point, present in this order, omitting what does not apply:

1. Two plain sentences: the result, then the next action.
2. Plain status lines: `Passed: <short check names>.` without commands, run references, notes or who ran them; and, only when a check failed, `Still failing: <what is wrong in plain words, and who handles it>.` If the team handles the failure, say the human need do nothing. When a handoff is saved, keep the full check records in `verify_with`, never in the message.
3. Fixed bold labels, each alone and followed directly by its code block: **Please run** with an `sh` block of human-only commands, without comments or reasons; **Commit message** with the scoped Conventional Commit message in a `text` block; **Files to commit** with a `text` block when other work is also in the worktree; **Clean up** with an `sh` block only when the task is complete and has a worktree; and **Resume with** with an `sh` block containing `cont <task-id>` only when a reset is needed while the task stays open. When a handoff is saved, keep human-only check reasons in `verify_with`, never in the message. The cleanup block contains `progress worktree cleanup <task-id>` and includes the editable reinstall command from the main checkout only when this session gave an editable install from the worktree.
4. Marked complete as plain text with one bullet each for the chunk and task, in the layout below. Mark one "done" only when this session's `progress chunk complete` or `progress task complete` for it succeeded. When the task was finished in one pass with no chunks, list only the task. Keep any saved `Qn` questions as plain text.
5. An **Over to you** request referring to the labels by name. Say what to do if human-only checks pass, including the commit and cleanup when applicable. If one fails, ask the human to paste the failing test name and its error here before any reset.

```markdown
Marked complete:

- <Plain chunk title> (`<chunk-id>`): done | still open
- <Plain task title> (`<task-id>`): done | still open
```

Then stop. Do not add a next-step section, restate the next chunk or task contract, or ask the user to confirm before continuing. The chunk record is already complete (or stays active for an HCOM Orchestrator at its own tool-call limit), and a fresh session resumes from the selected task's records.

## Wrapping up

- Settle the handoff: task completion clears it automatically; refresh it mid-task with `progress context set --task <task-id>` only for facts a fresh session cannot recover from the selected task's records
- Complete chunks and tasks per the flow above as you present them: mark CLI chunks and tasks done, and update release and queue state. Do not recreate an archive section in `PROGRESS.md`.
- If a dead end needs preserving, record one line in the active task record: `Approach X failed because Y; don't retry`. Omit it when nothing failed.
- Do not leave the progress CLI records or handoff context half-updated
