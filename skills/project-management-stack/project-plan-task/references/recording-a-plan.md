# Recording a plan

## Before writing

Use the project, task and release records to find the current task and place the new one. Fetch only the selected task record when needed. Use the [Progress commands](../../project-continue/SKILL.md#progress-commands) list for syntax and use JSON. Initialise only a confirmed project identity with the signature in `progress project init --help`. Use the CLI as the sole task store.

### Planning-quality gate

For a substantive task, check the plan against the `project-review-task` quality rubric before recording it. Invoke that skill explicitly for high risk or ambiguity, or once a genuine second reviewer is available. The author checking their own work does not replace independent review. Confirm the first usable version is observable and reflected in the chunk order.

Apply the clear planning language gate to tasks, chunks and decisions using `docs/progress-format.md`, or the Clear language rubric in `project-review-task` when that file is absent. Keep exact APIs, paths, commands, edge cases, constraints, failure behaviour, verification requirements and technical decisions when simplifying. Record a decision request and ask if clarity requires a product or architecture choice.

## Verification

Use the project's `AGENTS.md`, ordinary docs and `agent-run list --json` for repository facts, generated outputs, verification, expensive checks and forbidden operations. Use `agent-run detect --json` to preview likely checks and record their names. Classify each check as agent-runnable or human-only under the global Project facts rule. Record agent checks as `agent-run run <name> --json`, or `agent-run run --json -- <argv>` for a one-off. For human-only checks, record the exact human-facing command and reason under the global rule.

## Task fields

- **Identity and overview** give one task its problem and purpose. For a fault, write `Cause:` with evidence only when traced and `Suspected cause:` otherwise. Put the smallest usable end-to-end result on a `First usable version:` line. Begin the overview of a partially planned task with what is missing and prefix its title with `Needs planning:`, even if some chunks exist. Remove the prefix with `progress task rename`.
- **Done-when** lists observable outcomes in order, one `--done-when` per entry. Include public behaviour, invariants, constraints and applicable failure or recovery states such as loading, empty, denied, error, partial, stale, interrupted or recovery. State outcomes independent of tools and steps. Require an exact match or unchanged behaviour only if a real user or caller relies on it.
- **Exclusions** go last as an `Out of scope:` entry. Name plausible adjacent work omitted from the whole task, starting with anything the first usable version leaves out that no later chunk will deliver. Leave the entry out if no specific exclusion applies. Keep release-wide exclusions in the release overview. Never put a solution in done-when or rule it out under `Out of scope:` unless the human chose it and a decision record says so. Label proposed solutions as suggestions in the chunk description, or in the overview for a task without chunks. Use specialist skills for accessibility, security, error handling and testing.
- **Files and areas** identify the affected paths and areas. Pass one plain repo-relative path per `--file`, without annotations or a leading `./`, so overlap detection can match it. On `task edit`, repeat the full replacement list when changing files or done-when and omit the flag to keep the list. Use `--clear-files` to empty the file list. Done-when always needs an entry.
- **Verification** names the checks. **Split rationale** (`--split-rationale`) records why concerns are separate, why they come in that order and what stays together. Write reasons without repeating the chunk titles or count. Even for one chunk, name each concern considered for a split and where it goes, or say that none was considered.
- **Release, dependencies and position** express scheduling. Create a release first if needed. Update dependencies and position when new work changes the order. Use `progress task add --depends-on` or `progress task dependency add` for real prerequisites. Within a release the CLI enforces dependency order, so leave prerequisite ordering to that link.

## Chunk fields

Write the one `--review-question` before the description to test the chunk's boundary. Update it with `progress chunk edit --review-question` when narrowing or splitting a chunk.

Use the description for the step, interfaces added or changed, and any open questions. Record the structure plan for code work, which parts own each job, and any restructuring needed first. For a code task without chunks, put the structure plan in the task overview. Name the tests planned for a test chunk and the page and section for a docs chunk.

Start the description of the chunk that delivers the first usable version with `Delivers the first usable version.` Keep exactly one marker, including after replanning. The version arrives when that chunk is done and the human has accepted it.

### Outside review marker

End a milestone chunk's review question with `Outside review:` and a question about its design and craftsmanship when the chunk does any of the following.

- Sets how parts are split, including a new module or command or a boundary between parts
- Adds or changes a shared contract such as a data model, a shared function or a file format
- Sets a tool's behaviour for people or agents, including commands, help, output, exit codes, errors or prompts
- Makes judgement calls later work relies on, such as field inference, linked records or defaults
- Joins several parts for the first time, such as an entry point reading a complete input

One or two chunks usually qualify, typically the one setting the design and the one completing it. Omit the marker for routine bug fixes, review fixes, docs, test-only changes and small additions following a pattern already reviewed outside. Internal review checks whether the chunk works.

## Decisions, handoff and status

Use discoveries and decisions for verified facts, risks, costly assumptions and choices. Record a discovery for each file flagged during risk triage. Attach them to the release when shared across it and to the owning task otherwise. Put other release-wide planning detail in the release overview. Link a replacement decision with `--supersedes`. End each decision with what would reopen it, or say that nothing would.

For cross-repo work, record the main and auxiliary repos, their roles, permission limits, the validation owner and any downstream checks required before release, and the landing order. Include relevant PR links, task or session IDs, diagnostic paths and repo-specific risks.

Keep the current goal and next action in the `context` record, following the handoff instructions in `project-continue`.

Use `project-continue` to start work when implementation begins and to complete chunks and tasks. Block a task when an external blocker or unresolved decision makes it unsafe to continue, and unblock it only once resolved. If a decision affects only some chunks, save its open question and recommended default in those descriptions and leave the rest workable. Block the whole task for a decision only if the answer could change work across all of it.

For agreed work that is not due yet, offer `progress task park <id> --json`. Parking defers work that can proceed. Blocking means proceeding would be unsafe. Do not record a reason or due date for parking or raise parked tasks unprompted. The human decides when to bring them back with `progress task unpark <id>`. Announcing a newly parked idea under the discovered-work rule is part of recording it.
