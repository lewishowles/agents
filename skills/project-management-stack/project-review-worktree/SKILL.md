---
name: project-review-worktree
description: >
  Use this skill when reviewing uncommitted work before commit, on its own or against a task plan; or reviewing a PR, a committed diff, or code at a named path; or receiving review feedback. Assesses correctness, completeness, plan alignment, maintainability, tests, docs, and commit readiness without editing files.
---

# Project review worktree

Review uncommitted repository changes before commit. Default to review and recommendations only; do not edit files unless the user explicitly asks after the review.

## Scope

Look for regressions, missing work, weak tests, documentation gaps, and quality issues. The same method covers a PR or committed diff (inspect status, file names, and stats first, and read a patch only for the file or hunk a risk needs) and existing code at a named path (take the path as the scope and say what you covered, since there is no diff to bound it).

## Startup

If the diff changes this skill or another review rule, such as a rules file or an agent role file, review the whole diff against the base-branch version of that rule (`git show <base>:<path>`), not the edited copy. In the agent configuration repo, installed skills link to the main checkout: an edit made there is already live during its own review, and an edit made in a task worktree is the copy you are reading in the diff.

Gather routine orientation in one bounded call where possible. A supplied review packet may provide paths, prior results, exact commands, and unresolved risks; independently verify load-bearing claims instead of rediscovering unchanged facts.

## Skill routing

- For code, load `code-style` and the relevant language or framework skills, and check the changed code against them. Report a breach of their rules as a finding, not a matter of taste.
- For changed comments, documentation, test or `describe` names, descriptions, metadata, or other prose, load `writing` and read a few relevant pairs from its plain-English corpus before the craftsmanship pass.
- For changes to user input, rendered HTML, redirects, auth, or secrets, read the security guide in `vue`.
- For visible interface changes, load `frontend-design` and the building guide in `accessibility`. Read its auditing guide only for an accessibility audit.

## Review method

1. Identify the task from the request, handoff, and changed files. Read the relevant `progress` task and chunk records. List changed files with `git status --short` for worktree reviews.
2. Check whether the work is needed. Look for existing capabilities that already meet the requirement before assessing the proposed implementation. List the load-bearing claims and the cheapest evidence that could settle each one.
3. In a team, use the supplied check results. Judge whether they cover the current files and claims, and request any missing or outdated check as your role directs instead of running it. Outside a team, run checks yourself. When a safe, focused check or repro is already known, run it early and use its result to direct later reads. Run known non-mutating format and lint checks before manually reporting formatting findings. If command discovery is needed, inspect only enough context to identify it. Use `agent-run run <name> --json` for registered checks.
4. Inspect changed files in context and find current lines, prioritising paths connected to failed, blocked, or uncovered claims. Check edge and error states. Component tests must mount the component under test, not substitute markup.
   Review the structure of every changed source file alongside its callers and neighbouring modules. Use the `code-style` split signals to assess how its jobs fit together and where they overlap. Consider how the additions work together and whether their combined complexity makes the surrounding code harder to maintain. Flag a function or file that gains a separate job, or repeated parsing of one tool's output, even when each added line is correct. A fix within an existing job usually preserves the structure. File length alone never blocks approval.
5. Apply the **Comments & documentation** rule in `code-style` to every added or changed declaration, including changes to initialisers and bodies. Report missing or inaccurate documentation as a finding.
6. Compare implementation and documentation with the plan, risks, verification, and generated-source boundary. Reference documentation must match code; roadmaps may describe future work.
   For changed user docs, read the whole section as a reader would and apply [Documenting a change](../../writing-stack/writing/references/documentation.md#documenting-a-change). Misplaced text or prose explaining the code instead of its use is a Must-fix finding. So is a documented edge case or workaround for awkward product behaviour, unless the human approved it as a warning: the fix is to delete it and report the product problem, not to move or reword it.
7. Check whether the work passes its checks by taking a shortcut. If the diff changes the checks that judge it, such as tests, snapshots, lint or formatter rules, validation scripts, commit hooks or `agent-run` registrations, check whether the change made its own pass easier. Deleted or skipped tests, loosened assertions or rules, and regenerated snapshots each need a reason before approval, stated in the task record, the review packet or a code comment. An intended behaviour change recorded in the task counts as that reason, so an expected value or snapshot updated to match it is ordinary maintenance. A test deleted or skipped in the same diff that would otherwise fail is a finding until the author explains it. Whether or not any check changed, also look for two other shortcuts: source code that hard-codes or special-cases the inputs or expected values the tests use, and part of the task skipped or stubbed while the work is reported complete. Report any shortcut found in this step that has no stated reason as a Must-fix finding, which blocks acceptance.
8. Re-check deferred or forward-looking notes in the `progress` task and chunk records (e.g. "optional hardening", "if a third caller ever needs this") against this diff. In repos without `progress`, check `PROGRESS.md` if present. If a stated trigger condition is now met, treat it as a finding, not a resolved deferral.
9. Settle any remaining claims raised by source inspection with cheap, justified checks, run or requested as in step 3.
10. After reviewing correctness, apply the craftsmanship checklist to the current changed files. After a craftsmanship fix, repeat the pass over the whole current chunk.
11. Lead with findings and evidence gaps. State when no must-fix issue exists.

## Finding standards

Use **Must-fix** for correctness, regression, generated-boundary, required-verification, misleading-plan, security, or data-loss issues. A structural defect such as mixed responsibilities, a duplicated capability, or an unneeded mechanism or workaround is **Must-fix** when the code shows that the change introduces or worsens it. Cite that evidence and require a change to the code's structure. A comment or docstring edit alone leaves the finding open. American spelling that the change adds to our own identifiers, comments, docs, CLI or interface text, tests or agent instructions is **Must-fix**.

Use **Recommended** for non-blocking maintainability, test, documentation, accessibility, UX, performance, or developer experience improvements. Report structural defects the change leaves unchanged without blocking acceptance. Use **Nice-to-have** for polish.

Give each finding a file and line where possible, the problem, its effect, and a fix or decision proportionate to that effect. Mark speculation as conditional.

When a finding, fix, or received suggestion depends on how a library, tool or API behaves, check its documentation or source before recommending or applying the change. If you could not check it, say so, label the evidence **Static** or **Blocked** as Evidence status describes, and name what would confirm it.

## Craftsmanship checklist

Check each applicable convention against the changed files.

- **No single-use shared abstractions** — no shared or exported composable, helper, or test utility with one caller; a private function with one caller is allowed when it separates concerns or makes the caller clearer
- **Simplest viable shape** — compare with direct code; new helpers, registry fields, callbacks, options, and indirection must make current use clearer, not prepare for possible reuse
- **Naming and sibling consistency** — check that every changed name is clear and unambiguous beside neighbouring names, and that test, fixture, and helper names describe observable behaviour. A precedent does not excuse a weak or ambiguous name. Apply existing conventions where they help. Judge each new grouping on whether it makes the file clearer.
- **British English** — check every new name and piece of prose against the British English rule in the global rules
- **Prose** — read each changed comment, docstring, prop description, test or `describe` name, fixture value, metadata value, and documentation passage as a whole. Check that it stands on its own and uses plain, concrete words. Compare source-derived prose with the source for accuracy, conditions, uncertainty, attribution, canonical terms, and text that callers depend on. Judge each item individually, even when it repeats another one or was approved before. After a point fix, reread the whole sentence, paragraph, or value. Unclear or vague prose is a Must-fix finding.
- **UI craftsmanship** — for visible UI, preserve the canonical visual owner, make task and action hierarchy clear, cover relevant states and responsive transformations, and distinguish source inspection from rendered or interactive evidence
- **Blast radius** — for shared code, every caller, consumer, and sibling path handling the same concern is updated or unaffected, and no cached value, stored ID, error path, or fallback still assumes the old behaviour. Say so when the radius could not be traced
- **Rules enforced twice** — a rule that lives in two places (client validation and a server schema, a frontend option list and a backend enum) still agrees on both sides
- **Risk focus** — scrutinise high-churn files and high fan-in modules harder; defects cluster there
- **Built output** — for a library whose public surface comes from a build step, name the built artefact checked, or state that built-output evidence was not obtained and what that leaves unproven. Inspect only the exact expected output path

## Giving and receiving feedback

State what is wrong, why, and ideally the alternative. A clean change gets one line and the verdict; do not invent findings or record "this part is good" as one.

When you receive review feedback, read all of it before responding, since items can depend on each other. For each item, verify it against the code rather than memory, then respond with the action or reasoned pushback, not agreement. Push back when a suggestion breaks behaviour, lacks context, or conflicts with the architecture, and state a mistake of your own factually and fix it. Implement one item at a time and check it before the next.

## Evidence status

Classify each load-bearing acceptance criterion:

- **Observed** — seen in a rendered browser page or the running app
- **Executed** — a specific assertion or repro step ran and would fail if this claim were false, not merely that the containing suite exited 0
- **Static** — read the code and reasoned about it
- **Blocked** — could not be checked here, with the reason

**Static** evidence is enough for a claim that reading can settle, such as what an instruction says. A claim about runtime behaviour needs a check that exercises it, and a passing suite proves only what its tests cover. Rendered layout, visibility, overflow, and responsiveness are **Static** from jsdom or code reading, so they still need rendered evidence.

Give one verdict:

- **Approved** — the required checks passed on the current files, every load-bearing criterion has suitable evidence, and no Must-fix finding remains
- **Changes requested** — there is a confirmed Must-fix finding or a required check failed. List any missing evidence too
- **Not verified** — there is no confirmed Must-fix finding, but a required check did not run or a load-bearing criterion lacks suitable evidence. Missing evidence is not itself a Must-fix finding. Say what would settle it

A human-only check that is still waiting on the human does not by itself prevent **Approved**. List it and say what it leaves unproven. A check that agents could run but did not still prevents approval.

## Output

Use this shape:

```markdown
## Overall assessment

<Approved|Changes requested|Not verified>. <Missing evidence, if any.>

## Evidence status

- <criterion> — <Observed|Executed|Static|Blocked>. <Settling evidence, when needed.>

## Structure

- `<file>` — <one line naming each job, how the jobs fit together, any growth, and relevant overlap with neighbouring modules>.

## Craftsmanship

- Craftsmanship result: <ready or changes requested, based on the declaration and craftsmanship checks on the current files>. Skills applied: <only the skills loaded and applied>. <Actionable findings, if any.>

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

The source-fidelity and UI-craftsmanship checks adapt ideas from Benjamin Stelzer's `scoville-scribe-anti-ai-slop` and `scoville-ui-anti-ai-slop` skills, MIT licensed.

The blast-radius and cross-boundary rule checks adapt ideas from `alamops/skills`, MIT licensed.
