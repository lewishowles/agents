---
name: project-continue
description: >
  Use this skill when starting, resuming, completing or handing off tracked work, or reaching a tool-call limit during it. Use project-plan-task to design or split the work.
---

# Project continue

## Start or resume

1. Use the task named in the launch prompt or by the human. Otherwise select it with `progress next --json`. Before starting substantive work that has no task, create one with `progress task add`, supplying the slug, title, overview, done-when criteria and a `--file` for each path in scope. Use that task for the work and its handoff.
2. Use the task record, task handoff and Git status from the launch prompt when their labelled sections are present, unless a section says `Missing:` or names a different task or checkout. Read missing facts with `progress task get <task-id> --json`, `progress context get --task <task-id> --json` or `git status --short`, as appropriate. In a team, gather any other evidence through the role named in the Orchestrator's instructions.
3. Read the whole handoff and any document it links to. Respect any instruction to leave other work alone. Before handing back a check marked human-only because of an environmental failure, apply **When expectations break** in the global rules to see whether the failure still applies and whether an existing teammate can run the check. If `next_step` begins with `Ask the human first:`, ask the saved questions that later records do not already answer, with their labels and wording, before doing the work. Remove answered questions when you save the handoff. If a handoff points to completed work, continue from the current records. Ask the human to resolve a conflict if the handoff points to active or pending work and disagrees with the selected records.
4. Before implementation or the first dispatch of a chunk, compare the active or proposed chunk with its unfinished siblings. Use the chunk list in the task record or get it with `progress chunk list <task-id> --json`. Read the exact chunk record where the boundary is unclear. Narrow overlapping work with `project-plan-task` before proceeding.

For a new task or chunk, use `project-plan-task` for planning, including its review-size gate, early-version checking and three-chunk limit. A task titled `Needs planning:` needs a plan approved before implementation. Before a task's first chunk starts, use `project-review-task` to review the chunk plan. Ask any open question saved on the chunk and get approval for the proposal required by the global rules before starting substantive implementation. An already-approved active chunk can resume from its records.

Start a new task with `progress task start <task-id>` and use the chunk state returned by the command. When a task is in progress and its next chunk is pending, use `progress chunk start <chunk-id>`. If switching away from unfinished work, save any facts needed to restart it first. To start another task while a default task stays in progress, use `progress task start <task-id> --secondary` and refer to the secondary task by ID while working on it.

`progress task start` and `progress chunk start` refuse to start when the checkout has uncommitted changes, and list the changed paths. Use `--allow-dirty` only when every listed change is accounted for under the global Git status rule. The start commands also refuse when Git status cannot be read; report that to the human and never pass `--allow-dirty` for it.

## Record what changes

Keep the task and chunk records current when a decision changes the outcome, files, verification or risks. Record verified discoveries and agreed decisions with `progress discovery add` and `progress decision add`. Record a decision, correction or fact the human gives in chat before your next reply or dispatch, and update the chunk description when scope changes; a chat message, team message or handoff text is not a lasting record. Check the task's decisions and discoveries before asking the human. Give each fact one home, on the release if it applies to the whole release or on the task that needs it. If a verified fact would change what most future sessions do, propose a short `AGENTS.md` entry for it. Save interruptions promptly if a new session would otherwise repeat costly work or take an unsafe next step.

## Progress commands

Use these forms first. A `progress` usage error prints the correct usage, so read the error before reaching for help. Run `progress <noun> <action> --help` only when the error and this list leave a question unanswered. Flags without square brackets are required, `...` marks a flag you can repeat, and `--json` works on every command.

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

Watch for these two replacements:

- `context set` replaces the whole handoff, so every field you leave out is cleared
- On `task edit`, giving `--file`, `--done-when` or `--area` replaces that whole list, so repeat every entry you want to keep

Renames accept the title plainly or with `--title`, and notes accept their text plainly or with `--body`. Change a chunk's title with `chunk rename`, not `chunk edit`.

## Finishing work

When a chunk is ready to commit, use check results that cover the final files. Targeted checks during implementation can supply evidence that is still current. After later edits, rerun the affected checks. Comment edits can affect formatting and lint, and comments used by tooling can affect types, builds or behaviour.

Read the chunk's `review_question` before completing it. If it carries `Outside review:`, keep the chunk active until the human has had that review or declined it. Once the internal review and agent-runnable checks pass, tell the human what was done, what the outside reviewer should look at and what passed. In **Over to you**, ask them to type `/outside-review` in the current pane to prepare the packet and paste the feedback here, or reply "skip". Explain what later work depends on this review. If the session must stop before the packet is built, save preparing it as the next step and give `cont --outside-review <task-id>` under **Resume with**. If it must stop after the packet is built, save a request for the feedback or a decision to skip, and give `cont <task-id>`. Use the usual review and checks for any fixes from that feedback, then give the closing message.

When every check agents can run now has passed on the final files and any required independent review is settled, run `progress chunk complete <chunk-id>` as you present the work. Do this even when the human still has to run an install, a human-only check or a check that depends on either. Never keep work open, hold back the commit message or ask for a "passed" reply while those are waiting. Ask the human to commit once they pass, and to reply only if one fails. Complete the task with `progress task complete <task-id>` when the whole task is finished, including work completed without separate chunks. This also clears its handoff. Update release status or queue order if completion changes either. If the task is still open, save the handoff before presenting the chunk. The closing message ends the session, and the next chunk always starts in a fresh one. Never ask the human to reply that they have committed, and never offer to start the next chunk here. If they come back with a failed check, a correction or a decision about this chunk, deal with it in the same session without adding a chunk. Update the handoff if the fix makes it out of date, then give the closing message again.

At your tool-call limit, stop substantive work and leave unfinished records open. Follow the team's closure rules if working in a team. Save what remains, including checks that still need to run. Leave undispatched checks for the next session. If there is no task for unfinished work, create one and place it using the discovered-work rule in `project-plan-task` before saving the handoff. If the human sends results, feedback or answers after the limit, record them and update the next step before closing.

Never skip or shorten an independent review to fit the tool-call limit. If the review is still outstanding, record it in `verify_with` as `not run` or `out of date after later edits`, as appropriate, and put the remaining review in `next_step` for the fresh session.

### Save the handoff

Read the selected task's existing handoff before replacing it. Use `progress context set --task <task-id>` without fields to clear it when the records and worktree already supply everything a fresh session needs. To save a handoff, supply all six fields because omitted fields are cleared.

| Field                | What to save                                                                                                   |
| -------------------- | -------------------------------------------------------------------------------------------------------------- |
| `--current-goal`     | The outcome the next session is working towards                                                                |
| `--previous-step`    | The last state change that matters to the next session                                                         |
| `--next-step`        | Short numbered steps, one per line, starting with the first concrete action after the stop                     |
| `--standing-context` | Constraints the next session cannot recover from the task, chunk, discoveries or decisions                     |
| `--verify-with`      | Every required check with its exact command, state and run reference, plus the reason for any human-only check |
| `--stop-marker`      | The interruption or any in-flight command and its known state                                                  |

Keep the handoff focused on what the next session needs. Put durable facts in discovery or decision records. Leave the current team's assignments and status in the team system. The queue already tells the next session which task follows a finished one.

Use `next_step` for exact commands other than checks, including paths, arguments and setup. Use `standing_context` for facts already sent to the human or team that the records do not hold. In `standing_context`, give each failed approach worth avoiding one line that says what failed and why. Leave out facts already in the task, chunk, discoveries or decisions.

Check each consequential claim against current evidence before saving it or acting on it. For example, verify that a fix is present or that the cited passing run covers the final files.

When an open decision must be answered first, begin `next_step` with `Ask the human first:` and label the questions `Q1`, `Q2` and so on. Give each question a recommendation and put the numbered steps beneath the questions. Never save a commit request or a check as a question. Ask for those in the closing message, and keep the state of every check in `verify_with`. Save a question about later work in that task's handoff.

Use these five states in `verify_with`.

| State                           | Run reference                                                        |
| ------------------------------- | -------------------------------------------------------------------- |
| `passed on the final files`     | Passing run after the last relevant edit, or `reported by the human` |
| `failed`                        | Latest failing run, or `reported by the human`                       |
| `out of date after later edits` | Run that a later relevant edit invalidated                           |
| `not run`                       | `none`                                                               |
| `waiting on the human`          | `none` while a human-only check has no reported result               |

For each human-only check in `verify_with`, give its reason. For a policy, name it. For an environmental failure, give the check, provider, sandbox, relevant circumstances, exact error and date.

The closing message tells the human to come back if a check fails. If they resume with `cont`, report no failure and have committed the chunk, treat its human-only checks as passed instead of asking for the results.

When the human reports a failed check, record the command, failing file or test, error and any relevant stack frame as a discovery before continuing or resetting. Fix a failure in the chunk you just presented in the same session, without adding a chunk. For a failure reported in a later session, fix it in the open chunk, add a fix chunk if the task is still open, or place a follow-up after a completed task. Save the `failed` check state in the handoff for the work that will fix it.

### Closing message

Use this order for solo and team work. Omit sections that do not apply.

````markdown
<What was done.>
<What happens next.>

Passed: <short names of checks that passed on the final files>.
Still failing: <what is wrong and who handles it>.

**Please run**

```sh
<human-only check commands>
```

**Commit message**

```text
type(scope): subject

<body when needed>
```

**Files to commit**

```text
<paths for this work>
```

**Clean up**

```sh
progress worktree cleanup <task-id>
<editable reinstall command from the main checkout, when needed>
```

Marked complete:

- <Plain chunk title> (`<chunk-id>`): done | still open
- <Plain task title> (`<task-id>`): done | still open

The next orchestrator will ask you:
Q1. <saved question, word for word>

**Resume with**

```sh
cont <task-id>
```

> **Over to you:** <actions in order, using the section labels above>
> → **<Recommended action>.** <Reason.>
````

- Keep check commands and run references in the handoff, with human-only commands under **Please run**. When a human check must run in a task worktree, make `cd <worktree-path>` the first line of the **Please run** block.
- Show **Commit message** at a commit point, and **Files to commit** only if other work shares the checkout. For several agreed commits, head each one `Commit 1 of 2` and so on, with its message and file list together, and no combined list.
- Use **Clean up** only for a finished task with a task worktree, adding the reinstall command for any editable install from that worktree. `progress worktree cleanup` merges the task branch, so give staging, commit, merge or ancestry-check commands only when something unusual needs them.
- Under Marked complete, use `done` only where the completion command succeeded in this session. At the tool-call limit, use "Nothing marked complete." in place of the bullets and omit **Commit message**, **Files to commit** and **Clean up**.
- Show saved questions, the only requests that appear outside **Over to you**, when the next session needs answers. Show **Resume with** whenever the task is still open. Replace its command with `cont --outside-review <task-id>` only when the next step is to prepare an outside review packet.
- In **Over to you**, put human-only checks before committing, cleaning up or closing the session. At a commit point, ask for the commit and then any cleanup. For an open task, finish by asking the human to close any current team and use **Resume with**. Tell them to follow these steps without replying if any checks they run pass. They need to come back to this session only if a check fails, they want a correction, or this chunk still needs a decision from them. Ask for the failing test name and error if a check fails. Save questions about the next chunk in the handoff.
- If the team will handle a failure, say plainly that the human does not need to do anything about it.
