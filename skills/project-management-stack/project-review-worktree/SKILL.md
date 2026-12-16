---
name: project-review-worktree
description: >
  Use this skill when reviewing uncommitted work before commit, especially requests like "review the working tree", "check this before commit", "is this ready to commit", or "review these changes against the task plan"; or reviewing a PR, a committed diff, or code at a named path; or receiving review feedback. Assesses correctness, completeness, plan alignment, maintainability, tests, docs, and commit readiness without editing files.
---

# Project review worktree

Review uncommitted repository changes before commit. Default to review and recommendations only; do not edit files unless the user explicitly asks after the review.

## Scope

Look for regressions, missing work, weak tests, documentation gaps, and quality issues. The same method covers a PR or committed diff (inspect status, file names, and stats first, and read a patch only for the file or hunk a risk needs) and existing code at a named path (take the path as the scope and say what you covered, since there is no diff to bound it).

## Startup

Read `AGENTS.md`, `agent-run list --json`, the relevant `progress` task and chunk records, `git status --short`, and relevant changed files. In repos without `progress`, read `PROGRESS.md` if present. If agent-run has no registrations, use `AGENTS.md`, package scripts, and ordinary docs.

If the diff changes this skill or another review rule, such as a rules file or an agent role file, review the whole diff against the base-branch version of that rule (`git show <base>:<path>`), not the edited copy. In the agent configuration repo, installed skills link to the main checkout: an edit made there is already live during its own review, and an edit made in a task worktree is the copy you are reading in the diff.

Gather routine orientation in one bounded call where possible. A supplied review packet may provide paths, prior results, exact commands, and unresolved risks; independently verify load-bearing claims instead of rediscovering unchanged facts.

For structural questions, use a code index when available to find definitions and callers before deciding; otherwise use a scoped search. For the full lookup workflow, see `code-lookup`. Use targeted reads; avoid generated, vendored, cached, build, dependency, coverage, and binary output.

## Skill routing

Before judging code, load `code-style` and the relevant language or framework skills. Check claimed behaviour, edge and error states, callers, tests, documentation, and scope. Check that names, comments, and control flow are clear, declarations explain their role or caller contract, and the change avoids speculative abstractions and unrelated edits. For changed comments, documentation, test or `describe` names, descriptions, metadata, or other prose, load `writing` and read a few relevant pairs from its plain-English corpus before the craftsmanship pass. For changes to user input, rendered HTML, redirects, auth, or secrets, read the security guide in `vue`. For visible interface changes, load `frontend-design` and the building guide in `accessibility`. Read its auditing guide only for an accessibility audit.

## Review method

1. Identify the task from the request, handoff, and changed files. List them with `git status --short`; do not stage or commit.
2. List the load-bearing review claims and the cheapest evidence that could settle each one.
3. When a safe, focused check or repro is already known, run it early and use its result to direct later reads. Run known non-mutating format and lint checks before manually reporting formatting findings. If command discovery is needed, inspect only enough context to identify it. Use `agent-run run <name> --json` for registered checks.
4. Inspect changed files in context and find current lines, prioritising paths connected to failed, blocked, or uncovered claims. Component tests must mount the component under test, not substitute markup.
   Review the structure of every changed source file in context. Use the code-style split signals to examine how well its jobs fit together and where they overlap with neighbouring modules. Flag a function or file that gains a separate job, or repeated parsing of one tool's output, even when each added line is correct. Adding another job to a function or file that already mixes jobs makes it worse. A fix that stays within one of its existing jobs usually does not. File length alone never blocks approval.
5. Check every task-scoped added or changed `const`/`let` and named function or class, including changed initialisers and bodies, against the core style checks. Each needs a short comment or docstring that gives the reader information beyond the name. Report missing prose as a finding.
6. Compare implementation and documentation with the plan, risks, verification, and generated-source boundary. Reference documentation must match code; roadmaps may describe future work.
   For changed user docs, read the whole section as a reader would and apply [Documenting a change](../../writing-stack/writing/references/documentation.md#documenting-a-change). Misplaced text or prose explaining the code instead of its use is a Must-fix finding.
7. Check whether the work passes its checks by taking a shortcut. If the diff changes the checks that judge it, such as tests, snapshots, lint or formatter rules, validation scripts, commit hooks or `agent-run` registrations, check whether the change made its own pass easier. Deleted or skipped tests, loosened assertions or rules, and regenerated snapshots each need a reason before approval, stated in the task record, the review packet or a code comment. An intended behaviour change recorded in the task counts as that reason, so an expected value or snapshot updated to match it is ordinary maintenance. A test deleted or skipped in the same diff that would otherwise fail is a finding until the author explains it. Whether or not any check changed, also look for two other shortcuts: source code that hard-codes or special-cases the inputs or expected values the tests use, and part of the task skipped or stubbed while the work is reported complete. Report any shortcut found in this step that has no stated reason as a Must-fix finding, which blocks acceptance.
8. Re-check deferred or forward-looking notes in the `progress` task and chunk records (e.g. "optional hardening", "if a third caller ever needs this") against this diff. In repos without `progress`, check `PROGRESS.md` if present. If a stated trigger condition is now met, treat it as a finding, not a resolved deferral.
9. Run any remaining cheap, justified checks raised by source inspection.
10. After the correctness review, make a separate craftsmanship pass over the current changed files. Check every changed prose unit, test or `describe` name, and fixture or helper name and value for plain meaning. Names should describe observable behaviour and be clear alongside neighbouring names. Check whether each new grouping makes the file clearer and each new declaration or setup call follows the data flow near its callers and the code it composes. For source-derived prose, check claims, conditions, uncertainty, attribution, canonical terms, and working text contracts against the source. For visible UI, check the primary task and action hierarchy, canonical design-system choices, usability across affected states and responsive layouts, and claims that need rendered or interactive evidence. Judge each item on its own merits, without relying on task-record vocabulary, prior approval, or sibling patterns. After a craftsmanship fix, repeat the pass over the whole current chunk.
11. Lead with findings and evidence gaps. State when no must-fix issue exists.

Don't use `git diff` for routine self-review. For independent review, use targeted diffs or file reads when clearest, keeping output narrow.

## Finding standards

Use **Must-fix** for correctness, regression, generated-boundary, required-verification, misleading-plan, security, or data-loss issues. A structural defect such as mixed responsibilities, a duplicated capability, or an unneeded mechanism or workaround is **Must-fix** when the code shows that the change introduces or worsens it. Cite that evidence and require a change to the code's structure. A comment or docstring edit alone leaves the finding open. American spelling that the change adds to our own identifiers, comments, docs, CLI or interface text, tests or agent instructions is **Must-fix**.

Use **Recommended** for non-blocking maintainability, test, documentation, accessibility, UX, performance, or developer experience improvements. Report structural defects the change leaves unchanged without blocking acceptance. Use **Nice-to-have** for polish.

Give each finding a file and line where possible, problem, effect, and fix or decision. Mark speculation as conditional; do not invent requirements.

When a finding or its suggested fix depends on how a library, tool or API behaves, check that behaviour in its documentation or source before recommending it. If you could not check it, say so in the finding, label the evidence **Static** or **Blocked** as Evidence status describes, and name what would confirm it.

## Conventions

Check each applicable convention against the changed files.

- **Helper reuse** — reuse an existing helper, component, or command where it covers this
- **No switchboard drift** — a reused helper hasn't accumulated a boolean/option flag per new caller; that's a structural finding, not reuse
- **No single-use shared abstractions** — no shared or exported composable, helper, or test utility with one caller; a private function with one caller is allowed when it separates concerns or makes the caller clearer
- **Simplest viable shape** — compare with direct code; new helpers, registry fields, callbacks, options, and indirection must make current use clearer, not prepare for possible reuse
- **Naming and sibling consistency** — uses neighbouring conventions where they remain clear and suitable; precedent does not excuse a weak name, a name that is ambiguous beside the other names in this file, or unnecessary structure
- **British English** — every new name, comment, docstring, message, test name and passage of documentation or agent instruction uses British spelling; only a spelling an external API, dependency, language construct or third-party error message requires is exempt
- **Declaration placement** — each new declaration and setup call reads in data-flow order, next to its callers and the code it composes, not appended after an unrelated block
- **Documentation coverage and wording** — check for missing comments or JSDoc, then assess the wording separately. Read each changed comment, docstring, prop text, test name, description, metadata value, or documentation passage as a whole without relying on the diff or symbol name. Check that it is true, explains what the thing is or does, adds useful information beyond the identifier or mechanics, and uses plain, concrete words. Read repeated sibling wording individually. After a point fix, reread the whole sentence, paragraph, or value
- **UI craftsmanship** — for visible UI, preserve the canonical visual owner, make task and action hierarchy clear, cover relevant states and responsive transformations, and distinguish source inspection from rendered or interactive evidence
- **Blast radius** — for shared code, every caller, consumer, and sibling path handling the same concern is updated or unaffected, and no cached value, stored ID, error path, or fallback still assumes the old behaviour. Say so when the radius could not be traced
- **Rules enforced twice** — a rule that lives in two places (client validation and a server schema, a frontend option list and a backend enum) still agrees on both sides
- **Risk focus** — scrutinise high-churn files and high fan-in modules harder; defects cluster there
- **Built output** — for a library whose public surface comes from a build step, name the built artefact checked, or state that built-output evidence was not obtained and what that leaves unproven. Inspect only the exact expected output path
- **No out-of-contract changes** — every line traces to the task; adjacent improvements are findings, not edits

## Craftsmanship result

Before approval, complete the declaration, craftsmanship, and convention checks on the current files. Report actionable findings and list only the skills you loaded and applied. Give one short structural line per changed source file, covering its actual jobs and how well they fit together, how the file grew if it did, and relevant overlap with neighbouring modules. Name separate jobs separately; do not cover them with one broad label.

## Giving and receiving feedback

State what is wrong, why, and ideally the alternative. A clean change gets one line and the verdict; do not invent findings or record "this part is good" as one.

When you receive review feedback, read all of it before responding, since items can depend on each other. For each item, verify it against the code rather than memory, then respond with the action or reasoned pushback, not agreement. Push back when a suggestion breaks behaviour, lacks context, or conflicts with the architecture, and state a mistake of your own factually and fix it. Implement one item at a time and check it before the next.

Before applying a received suggestion that depends on how a library, tool or API behaves, check that behaviour in its documentation or source.

## Evidence status

Classify each load-bearing acceptance criterion:

- **Observed** — seen in a rendered browser page or the running app
- **Executed** — a specific assertion or repro step ran and would fail if this claim were false, not merely that the containing suite exited 0
- **Static** — read the code and reasoned about it
- **Blocked** — could not be checked here, with the reason

Rendered layout, visibility, overflow, and responsiveness are **Static** from jsdom or code reading. Do not approve unconditionally with a load-bearing Static or Blocked criterion: say what would settle it.

## Output

Use this shape:

```markdown
## Overall assessment

<Verdict, qualified when any load-bearing criterion is Static or Blocked.>

## Evidence status

- <criterion> — <Observed|Executed|Static|Blocked>. <Settling evidence, when needed.>

## Structure

- `<file>` — <actual responsibilities and how they fit, growth, and relevant overlap>.

## Craftsmanship

- <ready or changes requested>. Skills applied: <skills>. <Findings, if any.>

## Must-fix issues before commit

- [Severity] `<file>:<line>` — <issue>. Fix: <action>.

## Recommended improvements

- `<file>:<line>` — <improvement>.

## Nice-to-have ideas

- <optional idea>.

## Suggested plan updates

- <specific update>.

## Questions or assumptions

- <unknown>.

## Checks run

- `<command>` — <result>.

## Next step

<One concrete action.>
```

Use `None found.` or `None.` for empty sections, unless the user asks for another format.

### HCOM reviewer delivery

When this skill is used by an HCOM Reviewer, keep the complete output above as the durable `review` handoff record. Limit the live HCOM message to the verdict, one sentence per actionable finding, a compact verification summary with the first gap or failure, and the review record reference.

The source-fidelity and UI-craftsmanship checks adapt ideas from Benjamin Stelzer's `scoville-scribe-anti-ai-slop` and `scoville-ui-anti-ai-slop` skills, MIT licensed.

The blast-radius and cross-boundary rule checks adapt ideas from `alamops/skills`, MIT licensed.
