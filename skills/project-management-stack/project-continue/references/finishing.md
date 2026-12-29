# Finishing work

## Outside review

Once internal review and agent-runnable checks pass, tell the human what was done, what the outside reviewer should look at, what passed and what later work depends on the review. In **Over to you**, ask them to type `/outside-review` in the current pane and paste the feedback here, or reply “skip”.

If stopping before the packet is ready, save preparing it as the next step. After preparation, save a request for the feedback or a decision to skip. Apply the usual review and checks to fixes from the feedback before closing.

## Save the handoff

Read the existing handoff first. If the records and worktree already supply everything a fresh session needs, clear the handoff with `progress context set --task <task-id>` without fields. To save it, fill in all six fields.

- `--current-goal` holds the outcome the next session is working towards.
- `--previous-step` holds the last state change that matters to the next session.
- `--next-step` holds numbered steps, one per line, starting with the first action. Include non-check commands with paths, arguments and setup.
- `--standing-context` holds relevant constraints and facts the records do not hold, including information sent to the human or team. Put durable facts in discovery or decision records instead. Give each failed approach worth avoiding one line about what failed and why.
- `--verify-with` holds every required check with its exact command. Give the reason for each human-only check. Name the policy or record the check, provider, sandbox, relevant circumstances, exact error and date for an environmental failure.
- `--stop-marker` holds the interruption or any in-flight command and its known state.

In `verify_with`, give each check one of these five states and its run reference.

- `passed on the final files` uses the passing run after the last relevant edit, or `reported by the human`.
- `failed` uses the latest failing run, or `reported by the human`.
- `out of date after later edits` uses the run that a later relevant edit invalidated.
- `not run` uses `none`.
- `waiting on the human` uses `none` while a human-only check has no reported result.

Save only what the next session needs beyond the existing records and queue. Keep current team assignments and status in the team system.

Before saving, check each consequential claim against current evidence. For example, confirm that a fix is present or that the cited passing run covers the final files.

If a decision must come first, start `next_step` with `Ask the human first:`. Label the questions `Q1`, `Q2` and so on, give each a recommendation, then put the numbered steps below them. Save a question about later work in the relevant task's handoff. Put check and commit requests in the closing message.

If an independent review is still outstanding at the tool-call limit, record it in `verify_with` as `not run` or `out of date after later edits` as applicable, and include it in `next_step`.

## Closing message

Use this order for solo and team work. Include only the sections that apply.

1. State what was done and what happens next. Give the short names of checks that passed on the final files. For failures, say what is wrong and who will handle it. If the team will handle one, tell the human they can leave it with the team.
2. Under **Please run**, put the human-only check commands. Start the shell block with `cd <worktree-path>` when the checks need the task worktree. Keep agent check commands and run references in the handoff.
3. At a commit point, show **Commit message**. Add **Files to commit** with the paths in a text block only if other work shares the checkout. For several agreed commits, use headings such as **Commit 1 of 2** and pair each message with its own file list.
4. Under **Clean up**, give `progress worktree cleanup <task-id>` in a shell block only for a finished task with its own worktree. Add the reinstall command from the main checkout for any editable install from that worktree. Cleanup merges the task branch. Give extra staging, commit, merge or ancestry-check commands only when unusual circumstances require them.
5. Under **Marked complete**, list the applicable plain chunk and task titles with their IDs and `done` or `still open`. Use `done` only where the completion command succeeded in this session. At the tool-call limit, use “Nothing marked complete.” and omit **Commit message**, **Files to commit** and **Clean up**.
6. If the next session needs answers, say the next Orchestrator will ask the saved questions and show them word for word with their labels. These are the only requests that may appear outside **Over to you**.
7. Under **Resume with**, give `cont <task-id>` in a shell block whenever the task is open. Use `cont --outside-review <task-id>` only if preparing the outside review packet is the next step.
8. In **Over to you**, put human-only checks before committing, cleaning up or closing the session. At a commit point ask for the commit, then any cleanup. For an open task, finish by asking the human to close any current team and use **Resume with**. Ask them to return to this session only for a failed check, a correction or a decision about this chunk. For a failed check, ask for the command, the failing test and the error. Never ask them to confirm the commit.
