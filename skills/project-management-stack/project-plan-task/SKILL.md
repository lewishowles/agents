---
name: project-plan-task
description: >
  Use this skill when the user raises an unsettled idea, or when adding work to a progress CLI plan, splitting a task into chunks, planning commits, or preparing an implementation proposal. Covers placement, releases, chunks, dependencies, and handoffs.
---

# Project plan task

Add new work to an existing project plan managed by the `progress` CLI. Decide where the work belongs before creating its records, and keep each task reviewable as one coherent outcome.

## Implementation proposals

Leave out framework APIs, internal types, patterns and mechanisms unless the human must choose between them. Name every new public API, such as a new prop or command, because the human will use it. Split any function the proposal names whose job needs "and" to describe, such as "checks the model and fills in defaults", or drop one of its jobs. Update the task record's file list and bookkeeping yourself without mentioning it. Do not add a closing recap. Approval comes from the human's reply. A numbered question does not stand in for approval. Add an **Over to you** block only for a decision. For a bug fix that needs approval, start with the **Cause**, **Fix** and **Rejected** alternative from the global rules; a small fix needs nothing more. For a larger fix or any other change, use this layout without a preamble:

1. The task's plain title, then the chunk's plain title on the next line, never their IDs. Without records, use one short plain name.
2. Two lines: `After this you can: ...` names something the human can do or see once the chunk lands; internal progress does not count. The second line reads `Original goal: ... / Added since: ...`: `Original goal:` quotes the task's `First usable version:` line (or its done-when list when there is no such line), and `Added since:` lists each extra the human approved after planning, or `nothing`. Without records, give the human's original request and anything they have added since.
3. **What we'll do:** Short, plain-worded steps saying what each does, with a file in brackets where helpful, for example "Add the right-click menu with Show Timer and Quit (`MenuBarMenu.swift`)". Give any noticeable change beyond the main goal its own step and a question if it is a real choice. Explain a step separately only if it would otherwise look odd. For a change to a visible layout, add a small text sketch showing where things will sit.
4. **How it's organised:** For code changes, one short line naming the parts and what each does, for example "One part talks to Git, one decides what to keep, and one writes the message".
5. **Why:** Explain the approach in terms of what the human gets.
6. Add only sections with content, in this order: **Changes from the plan:** for changes to the task's promise and nearby changes with the same purpose, as named options with a recommendation; **Manual steps later:** for each action needed after approval, in plain words with its timing and without commands or code blocks (give the exact command when it is time); then an **Over to you** block for decisions and anything else needed before approval.

## Progress CLI

The main top-level nouns are:

- `next`
- `project`
- `release`
- `task`
- `chunk`
- `discovery`
- `decision`
- `context`

For the exact syntax of each command, use the progress command list in the `project-continue` skill. Run `progress <noun> <action> --help` only for a command or flag that list does not cover. Use JSON output where the command provides it.

Initialise a project only when its identity is confirmed, using the exact command signature from `progress project init --help`.

Do not write the progress database directly or use a second task store.

## Project facts

Use `<project-root>/AGENTS.md`, ordinary docs, and `agent-run list --json` to choose verification commands, generated outputs, expensive checks, forbidden operations, and repository context.

Use `agent-run detect --json` to preview likely commands and record their names in the plan. Register a missing command during implementation or verification with `agent-run detect --add <name>` (repeatable) or `agent-run detect --all`, then report what you registered. Do not register commands during planning or review. First mark each planned check as agent-runnable or human-only under the definition in the global Project facts rule. For agent-runnable checks, use `agent-run run <name> --json` in verification instructions or `agent-run run --json -- <argv>` for one-off commands. For human-only checks, use the human-facing command form in the global rules, and give the exact command and reason.

## Workflow

1. **Discuss**: identify all known decision-blocking questions about requirements, scope, and dependencies, then ask them together before writing progress records. Do not cap this initial set. A question is consequential when its answer would materially change requirements, scope, observable behaviour, an important trade-off, or a dependency. Ask another round only when an answer settles the prerequisite for a known question or reveals a new consequential unknown.
   - Run this discussion automatically for a task still titled `Needs planning:` or new work the user describes before its approach is agreed, including ideas raised in chat. Skip it for routine fixes with clear expected behaviour and for implementation steps the user has already approved, while the work stays within the agreed scope; a new consequential requirement reopens it.
   - For ambiguous or consequential work, group questions by dependency. In each round, ask every question whose prerequisites are settled, give a recommended default, then reassess after the reply. Do not ask downstream questions that assume an answer still open.
   - Look up anything the repository, records, or sources can answer instead of asking the user. Use the relevant prompts in **Planning for learning** to challenge only consequential assumptions. Phrase each recommendation so the user can accept it by saying "yes".
   - Choose defaults for incidental details yourself, and state those defaults and any other assumptions you are carrying forward.
2. **Risk triage** (opt-in): identify high-risk files before planning:
   - **Git churn**: `git log --oneline --since="1 month ago" -- <path> | wc -l` means recent change count; high churn can indicate a defect-prone area.
   - **Complexity**: measure large files or high function counts with a targeted symbol or file check.
   - **Fan-in**: use a scoped `rg -w` for a known symbol or codebase-memory for a broad multi-hop impact question.
   - Record files high on two or more signals as a `discovery` on the task.
   - Skip this step for routine, single-file, or familiar work.
3. **Locate**: use the `project`, `task`, and `release` records to identify the current task and the new task's position. Fetch only the selected task record when needed.
4. **Approach exploration** (opt-in): for complex tasks, surface two or three approaches with tradeoffs and wait for the user's choice before writing records. Skip this for single-file, obvious, or already-decided work.
5. **Reorganise**: if the new work changes later dependencies or ordering, update the task dependency and position. Add a release first when the work belongs to a new release.
6. **Record the whole plan**: when the discussion covers more than one task, add a task record for every task discussed, in queue order, before planning any one of them in detail, so nothing depends on the session's context surviving. Start the title of each task that isn't fully planned with `Needs planning: `, and begin its overview with what is still missing, for example "Still needs: a decision on whether the table keeps sorting on mobile". This applies to tasks with no chunks and to tasks with only some of them. Remove the prefix with `progress task rename` only once the task has passed the planning-quality gate and the user has reviewed it.
7. **Insert**: establish the first usable version, then apply the task-boundary gate. Record the task, its split rationale and all known chunks in the same pass, with decisions first and mechanical work last. Add a chunk later only when its boundary was genuinely unknown earlier.
8. **Review checkpoint**: after fully planning one task, stop for review. Report the task's plain title (with its ID for reference) and the plain title of each created chunk without copying the whole record into chat, and ask only whether the order and split look right. Leave out verification commands and suggested commit messages: both belong in the closing message, which reports agent-runnable check results and gives the human only human-only checks. Showing commands here reads as a request to run checks and commit now. List every task still titled `Needs planning:` as still to plan. Don't say the plan is updated while any task that was discussed has no record. If the user challenges a record or answers an open decision, fetch only that task record, apply the available CLI change, and wait for approval before implementation. If the CLI cannot represent the requested change, stop and ask instead of editing the database or inventing a parallel file.
9. **Update handoff**: keep the current goal and next action in the `context` record.

## Planning for learning

For non-routine or consequential work, establish only the prompts that apply:

- Problem, beneficiary, and observable success condition
- Assumption with the highest cost if wrong, and the earliest evidence that can test it
- For a deadline, whether date or scope is fixed, plus the first work that may be de-scoped
- Smallest usable end-to-end path, including deliberate manual steps
- For production-affecting work, deployment, observation, support, and reversal needs

Record durable facts verified during planning in `discovery` and `decision` records rather than in an unstructured plan file. Attach each one to the release when every task in it shares the fact, and to the task otherwise. When a decision replaces an earlier one, link it as superseding that decision.

End each `decision` body with the condition that would reopen it: a dependency release, a measurement, a product change, or an explicit statement that nothing would. Compaction checks that stated condition to decide whether the entry still earns its place, instead of re-judging every decision from scratch.

## Cross-repo work

When a task may span more than one repository, make the repo boundary explicit before adding the task. This gives us most of the coordination benefit of a synthetic monorepo without requiring a hosted tool or account.

Capture these facts in the task record, or its chunks:

- **Main repo**: where the parent task should run and where most local commands apply
- **Auxiliary repos**: repos needed for read-only context, implementation, generated output, examples, or downstream validation
- **Relationship**: package consumer, API client, generated-output consumer, documentation/example repo, CI dependency, or release baseline
- **Permission boundary**: do not clone, add, edit, push, open PRs, or run remote/networked commands in another repo without explicit user approval
- **Validation owner**: which repo's diagnostics prove the change, including any downstream checks required before release
- **Landing order**: which repo must land first. A file that is live as soon as it is saved, such as a sourced shell script, must not point at something that exists only in a task worktree. Before moving a path, search every repo that uses it
- **Handoff references**: PR links, task or session IDs, diagnostic log paths, and repo-specific risks

For broad dependency questions, start with local evidence, pick one lookup tool for the question (a code index such as codebase-memory for callers and dependencies, a scoped text search for known symbols and literal strings), and stop once the affected files are known. For the routing table, see `code-lookup`. If the affected repo set is still unclear, record a decision request and ask before expanding the working set.

## Placement principles

- Whenever one task must follow another, record the dependency with `--depends-on` on `progress task add` or with `progress task dependency add`. Within a release, `progress` then keeps the dependent task after its prerequisite and refuses moves that would break that order, so do not place prerequisites by hand with `--position`. The task list shows the link as "waiting on #n".
- Treat each active task as an execution boundary.

### Task-boundary gate

A task owns one coherent feature or outcome and may contain several ordered chunks. Each chunk has one reviewable outcome and focused verification. Create a separate task for independently schedulable feature work, decisions, dependencies, or release boundaries, not merely because the feature needs several implementation steps.

For every code task, record a short structure plan naming the parts and what each owns. Check the code being extended against the code-style split signals, and plan to restructure it first only when it has a structural problem, such as mixed responsibilities. For a new capability, assess whether existing code can meet the need directly, be extended, or replace the proposed functionality, and name the code you checked. Include a neighbouring repository only when it is likely to have the same capability, such as the shell configuration for a command-line tool. If the capability already exists, give a substantive reason for another implementation. Routine changes need no search of other repositories.

Split the task when it would need separate review decisions for public behaviour, packaging or release work, documentation unrelated to the changed interface, or another independently verifiable outcome. Keep documentation with the interface it explains.

For a chunk that adds or changes tests, use [How much to test](../../testing-stack/test/references/planning.md#how-much-to-test) to decide which tests it needs, and name them in its description.

Before proposing or planning any user docs, use [Documenting a change](../../writing-stack/writing/references/documentation.md#documenting-a-change) to decide whether readers need them, and plan none if they do not. For a chunk that does change user docs, name the page and section in its description. Use the same guide to choose the section and recheck the placement of earlier docs the change extends.

Plan each task around one primary question for the reviewer. Before creating it, inventory only the substantive concerns needed to deliver the agreed scope, such as data and state, interaction and accessibility, presentation states, framework integration, public API, and delivery documentation. Finding another concern does not by itself justify expanding the task. Treat each needed concern as a candidate chunk and combine them only when reviewing one without the other would be misleading. Record why the task is split the way it is in `--split-rationale`. Give reasons only: why these concerns are separate, why they come in this order, and what was kept together and why. Do not state a chunk count or list the chunks; the chunk records already hold both, and a count goes out of date as soon as a chunk is added. This applies to every task, not only multi-chunk ones. For a task with a single chunk, name each concern you considered splitting off and where it lives instead (another task, a later release, or out of scope), or say that nothing else was considered. A rationale that only restates the task, such as "One configuration change with one check", does not meet this.

Give every chunk a `--review-question`: the one question a reviewer answers when reading its commit, such as "Is the retry policy right?". Write the question before the description, because it is the test of the chunk's boundary. When you narrow or split a chunk, update its question with `progress chunk edit --review-question`.

Mark a milestone chunk for outside review by ending its review question with `Outside review:` followed by a question for the outside reviewer. Add the marker when the chunk:

- sets how parts are split up, such as a new module or command, or the boundary between two parts
- adds or changes a shared contract, such as a data model, a function other parts call, or a file format
- sets how a tool behaves for the person or agent using it, such as its commands, help, output, exit codes, errors, or prompts
- makes judgement calls that later work relies on, such as inferring fields, linking records, or choosing defaults
- brings several parts together for the first time, such as an entry point that reads a complete input

Most tasks need one or two marked chunks, usually the one that sets the design and the one that completes it. Leave the marker off routine bug fixes, review fixes, documentation, test-only changes, and small additions that follow a pattern already covered by outside review. Ask the outside reviewer about the chunk's design and craftsmanship; the internal review checks whether it works.

### Review-size gate

Size each chunk so one session can finish it, including one round of fixes after review. If a chunk is likely to need more than one round of review fixes, split it, or say in its description why it cannot be split. If the review question needs "and" to join two concerns a reviewer could accept or reject separately, split the chunk; the same test applies to chunks added part-way through a task.

Sibling chunks must not overlap. When splitting a coarse chunk, narrow or replace it so its scope does not subsume the new chunks.

Use three substantive files as a soft ceiling for one chunk, judged by review effort, not raw file count. A substantive file is one where the changed lines carry logic, tests, or prose the reviewer must read; a one or two line change (a registration, an import, a config value) does not count. Split a dense file across chunks when it contains several behaviour slices. Broad outcomes such as `complete component`, `full public API`, or `all integration` fail this gate unless the change is genuinely small.

An ordered task may use intermediate chunks that are not a complete feature when each is internally consistent, has focused verification, and is not presented or released as complete. Keep the task active until all required chunks are complete.

Plan commits for human comprehension. Technical coherence and shippability do not by themselves make a commit reviewable. Default each commit to one primary review question, the tests it needs, and directly required supporting changes. Split whenever a reviewer could reasonably understand, accept, or reject part independently, including when several behaviour slices live in one file.

### Planning-quality gate

Before recording a substantive task, check the plan against the quality rubric in `project-review-task`. Invoke `project-review-task` explicitly for a high-risk or high-ambiguity task, or once a genuine second reviewer is available; a solo run by the model that wrote the plan does not replace an independent check.

Check that the first usable version is present, observable, and reflected in the chunk order.

Task records, chunks, and decisions must meet the clear planning language gate in `docs/progress-format.md`. Where that file is absent, use the Clear language item in the `project-review-task` rubric, and keep exact APIs, paths, commands, edge cases, constraints, failure behaviour, verification requirements, and technical decisions when you simplify wording. If clarification would require a new product or architecture decision, record the decision request and ask instead of guessing.

## Where planning detail lives

Put planning detail in the progress records rather than a separate design file:

- Problem, purpose, and the first usable version: the task overview. When the task fixes a fault, write `Cause:` with the evidence only if you traced it. Otherwise write `Suspected cause:`. Name the first usable version in one line starting with `First usable version:`, naming the smallest end-to-end result the human would use, including deliberate manual steps. For a small fix, the first usable version is the fixed behaviour itself. For example, for a replacement for a team messaging tool: `First usable version: Two agents can send and receive messages in a new session.` Whether the human already uses the tool is a project fact, kept as one line in the project's root `AGENTS.md`: `Human using the tool: not yet (<date>)` or `Human using the tool: yes (<date>)`. Read that line first. Ask the human only when it is missing, then add it. Never ask again while the line exists; change it only when the human says they have started using the tool for real work.
- Observable outcomes, public behaviour, and failure or recovery states, with exclusions as a final `Out of scope:` entry: done-when
- Checks: verification
- Affected paths and areas: files and areas
- Why the work is split this way: the split rationale
- Step-level detail, including the interfaces each step adds or changes, and that step's open questions: each chunk description
- Risks, costly assumptions, durable findings, and choices: `discovery` and `decision` records

Release-wide detail goes in the release overview, or in `discovery` and `decision` records attached with `--release`.

## Task records and chunks

Name chunks and planned commits by their behavioural outcome. Do not prefix names with sequence numbers such as `Commit 8`, `Chunk 3`, or `5a` unless the user explicitly requests numbered grouping.

Use one `task` record for the work: identity, overview, done-when, split rationale, files, areas, verification, release, and position.

Done-when is the stable "what": a list of observable outcomes, one `--done-when` each, in the order given. The entries describe outcomes, public behaviour, invariants, constraints, and relevant states, independent of tools. For public, user-visible, or behaviourally significant work, name only the applicable failure and recovery states, such as loading, empty, denied, error, partial, stale, interrupted, or recovery. Keep it observable and invariant-focused, not implementation or testing steps. Never name the solution here or rule out an alternative to it under `Out of scope:`, unless the human made that choice and a `decision` record says so. For example, write "Unit tests pass in a checkout with no .env file", not ".env.test sets a placeholder group ID". Put a suggested solution in the chunk description, or the task overview when there are no chunks, labelled as a suggestion. Route accessibility, security, error handling, and testing mechanics to specialist skills.

Require an exact match or unchanged behaviour only when a real user or caller depends on it. Otherwise, describe the outcome instead of using exactness as a safety net.

Make the final done-when entry start with `Out of scope:` and name the adjacent work a reader could reasonably assume is included, starting with anything the first usable version leaves out that this task will not deliver either. Work saved for the task's later chunks is not out of scope. For the messaging example above: `Out of scope: Restoring sessions; sessions stay short.` Tasks have no separate non-goals field, and every delegation packet has to state explicit non-scope, so a task without this makes each handoff redraw the boundary from memory. Name a specific exclusion or leave the entry out; a generic "nothing else is in scope" line adds nothing. Release-wide exclusions go in the release overview.

Files are a list too. Give each file its own `--file`, rather than joining several into one value. Write each entry as a plain repository path with no notes after it: the task list marks a ready task "can run in parallel" only when its files do not overlap current work, and an entry such as `render.py (new function)` or `./src` never matches, so the task can be wrongly marked safe to start.

On `task edit`, repeating either flag replaces that whole list with the values given, so pass the done-when entries or files you want the task to end up with, not just the new ones. Omitting a flag leaves its list alone. `--clear-files` empties the file list; there is no matching flag for done-when, because a task always has at least one entry.

The first chunks must deliver the first usable version. Mark the chunk that makes it available by starting its description with `Delivers the first usable version.` The first usable version has arrived when that marked chunk is done and the human has accepted it.

Use **early-version checking** while working towards the first usable version if the task overview has a `First usable version:` line and the project's root `AGENTS.md` says `Human using the tool: not yet`. Test the main path (the steps the human takes every time they use the tool), keep the existing checks and code-quality standards, and run one review pass. Fix correctness and code-quality findings and have the fixes reviewed. Park optional extras and polish as separate tasks. Use full checking in all other cases and resolve every actionable finding before presenting the chunk for acceptance.

Apply the three-chunk limit before proposing another chunk: count the chunks completed since the task started, or since the latest `progress decision add` recording an approved smaller plan. If three or more are done and the marked chunk is not among them, stop and propose a smaller plan instead: the shortest route to the first usable version, with the remaining extras parked as their own tasks. The smaller plan marks one chunk to deliver the first usable version and removes the marker from any other chunk. Start no further chunk until the human approves it, then record that approval as a decision on the task so later sessions count from it. A task whose overview has no `First usable version:` line is exempt from this limit until it is replanned.

Start a task when implementation begins. Block it when an external blocker or unresolved decision makes it unsafe to continue, and unblock it only when that condition is resolved. When an unresolved decision affects only some chunks, record the open question and its recommended default in those chunks' descriptions and leave the rest workable; block the whole task only when the answer could change work across all of it. For agreed work that is not due yet, offer to park the task with `progress task park <id> --json`. Parking means nothing is wrong with the work; blocking means it is unsafe to continue until something is resolved. Do not record a reason or due date for parking, or raise parked tasks unprompted. The human decides when to bring the work back with `progress task unpark <id>`. Complete each chunk as you present its finished, verified work. Complete the task after the final chunk, when no pending or active chunks remain. Never infer status from Git state.

### Discovered-work rule

Work discovered during a chunk stays in that chunk only when it answers the chunk's recorded review question. Put cross-cutting or unrelated implementation in its own chunk, or in a separate task when it is independently schedulable.

When discovered work enters the queue as a separate task, place it relative to the current task, or the task just worked on when there is no current task. Put it before that task if the new task blocks it, directly after it if it builds on or fixes the files or behaviour that work touched, within the same release if it belongs there, and otherwise by its value against the tasks already queued. Set its position explicitly with `progress task move`, using `--before` or `--after`, and `--release` when it belongs to a release, then state the position and a one-line reason in the handoff or closing message.

Create a separate task for each idea left for later as soon as it arises, and park it straight away with `progress task park <id> --json`, without asking first and without setting its queue position; do not list such ideas inside the current task. Name each parked idea and its ID in the message where you park it, so the human knows it exists; this does not count as raising parked tasks unprompted.
