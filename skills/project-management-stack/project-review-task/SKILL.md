---
name: project-review-task
description: >
    Use this skill when assessing a task record or implementation plan before coding, consolidating independent peer review packets, or combining another agent's or reviewer's suggestions into next steps, checking repository truth, scope, evidence, and readiness. For direct code review, use project-review-worktree.
---

# Project review task

Review the task before coding to decide whether the work is necessary and the plan is clear, proportionate, and verifiable.

## Scope

Review planning quality, not an implementation diff, commit range, or existing `PROGRESS.md` roadmap. Keep the task's contract separate from implementation mechanics, specialist skill guidance, and delivery coordination.

## Modes

- **Independent review** is the default. Leave the task record and implementation files untouched. Review the task without contacting a planning peer or reading the other model's packet, even if it already exists. Then write the complete packet to `.agent/reviews/<task-slug>.<model>.md` (see Output). Report a one-line verdict summary and the packet path in chat; `Safe to reset: no` only while the review is in progress, `Safe to reset: yes` once the packet file is written.
- **Consolidation** is available once this model's own packet file exists for the task. Read both models' packet files from `.agent/reviews/` and check them against the current task as described under Consolidate reviews. Do not begin a second independent review, or implement the task.

- **Feedback synthesis** applies when the user supplies advice, a plan, review notes, or suggestions from another agent, reviewer, or prior thread and asks what to keep, change, reject, or add. It needs no task record; follow the section below.

## Resolve the task

Resolve exactly one task from the `progress` CLI records:

1. Use an explicit task ID from the request or handoff with `progress task get <task-id> --json`.
2. Otherwise run `progress next --json` and use its returned task record.
3. If the request names a task slug or title, match one exact task in `progress task list --json`, then retrieve it with `progress task get <task-id> --json`.

If the supplied ID or name does not resolve, or the lookup is ambiguous, stop and report the task IDs and names returned. Do not choose a fuzzy, partial, newer, or more convenient match.

## Review method

1. Record the task ID and `updated_at` value from the resolved task record.
2. Apply the quality rubric. Raise a finding only when the evidence supports a concrete planning change.
3. Before giving the verdict, run `progress task get <task-id> --json` again. If the record or its `updated_at` value changed during review, stop with a stale-review result.
4. Report one verdict. Use `Ready as written` only when no **Must-fix** or **Recommended** finding remains.

## Consolidate reviews

1. Retrieve the task record with `progress task get <task-id> --json` and compare its ID and `updated_at` value with the values recorded in your own packet. Do not repeat task-name resolution or reread the task solely for this check. Stop with a stale-state report if either value differs.
2. Compute the opposite model's packet path from the same task slug (see Output) and read it directly. Stop with a missing-packet report if the file does not exist; do not wait, poll, or contact the peer.
3. Verify that the opposite packet's recorded task ID and `updated_at` value match your own packet and the current task record. Stop without editing on any ID or timestamp drift, or if either packet is incomplete. For a missing, stale or incomplete packet, report the exact condition, both packet paths and each task ID and `updated_at` value you could read.
4. For every finding in both packets, choose `accept`, `combine`, `refine`, or `reject` and state the evidence-based reason and source packet. Preserve a strong task unchanged when no finding justifies an edit.
5. Edit only the resolved task record through supported `progress` CLI commands. Do not edit review packets, planning roles, handoff files, `PROGRESS.md`, or implementation files, and never implement the task during consolidation.
6. Report every decision as a one-line summary and the task edits made (see Output). No message to the opposite peer is needed — consolidation only reads its packet file.

## Synthesise feedback

Combine the supplied feedback with your own judgement into one stronger recommendation set, not a commentary on whose answer is better. Analyse only; edit files only if the user asks afterwards.

1. Identify the task or decision the feedback responds to, and extract its concrete claims, recommendations, and assumptions.
2. Test each against available evidence, project constraints, user goals, proportionality, and cost. Read repository files only when the feedback cannot be judged from the text provided, and say what needs checking rather than guessing.
3. Keep the strongest ideas as practical recommendations. Push back on weak, unsupported, redundant, risky, or overbroad ones, but do not reject an idea only because another agent proposed it. Add missing ideas only when they materially improve the outcome, labelled optional or exploratory unless necessary; do not invent requirements or pad with speculative upgrades.
4. Group rejections that fail for the same reason and name the recurring pattern behind them. Do not list every weak idea to prove it was considered.

Prefer correctness and user intent before polish, small high-impact fixes before broad rewrites, and project conventions before novel architecture. Answer with these sections, writing `None.` for an empty one: what to keep, what to change or push back on (each with the reason and a better option), additional ideas, ordered next steps, risks and open questions limited to an observed failure or a concrete unresolved scenario, checks run, and one next action.

## Quality rubric

- **Purpose** — establish whether the work is needed before assessing how it would be done. Identify the problem, who faces it, and what outcome they could observe. Check whether existing capabilities already meet the need before considering alternatives.
- **Repository truth** — verify named paths, commands, generated boundaries, dependencies, and existing patterns against current repository evidence.
- **Clear language** — a reader without the investigation context can understand each requirement; statements name the relevant subject and action, bullets do not compress separate requirements or decisions, unfamiliar terms are explained, and confirmed requirements, recommended defaults, and unresolved questions remain distinct.
- **Behavioural contract** — inputs, outputs, states, boundaries, and relevant failure or recovery behaviour are stated without implementation recipes.
- **Task boundary** — one coherent outcome, explicit non-goals, and independently reviewable files and verification.
- **Chunk review** — use the [review-size gate](../project-plan-task/SKILL.md#review-size-gate) and the [criteria for the `Outside review:` marker](../project-plan-task/references/recording-a-plan.md#outside-review-marker) to check each chunk.
- **Dependencies** — real prerequisites, cross-repository relationships, permission limits, and sequencing are named.
- **Altitude** — enough detail to act safely, with no speculative architecture or line-by-line solution disguised as a requirement. Treat a solution in done-when, or an alternative ruled out under `Out of scope:`, as Must-fix unless a `decision` record shows that the human chose it; it belongs in the chunk description, or the task overview when there are no chunks, as a suggestion. Treat an untraced cause that is not labelled `Suspected cause:` as Must-fix.
- **Working path** — check how soon the chunks produce output the user can run, whether a simpler path gets there sooner, and which real user or caller needs each proposed error state, option, and rule.
- **Maintainability** — check the cumulative complexity of the proposed abstractions, options, and process against the problem they solve. For code work, flag a missing structure plan, a missing restructuring step where the planned work extends an existing structural problem, or a duplicate capability without a substantive reason. Check that the plan assesses reuse before proposing a new capability.
- **Acceptance and verification** — each load-bearing claim has observable evidence, with static, executed, observed, or blocked checks distinguished where useful.
- **Risks and proportionality** — concrete failure modes, recovery paths, and checks match the task's impact and complexity; every reservation must name an observed failure or a concrete unresolved scenario traced from changed lines to a real consumer or public contract, and must not withhold approval or reduce stated confidence because a linked issue or PR description is absent, untouched behaviour lacks tests, or a future defect is hypothetical.

## Finding standards

- **Must-fix** — stale or false repository facts, missing contract or boundary, unsafe ambiguity, impossible acceptance, missing required verification, or a risk that blocks implementation.
- **Recommended** — a material maintainability, evidence, failure-state, or clarity gap that should be corrected before implementation, including context-dependent shorthand that makes the contract harder to interpret safely.
- **Nice-to-have** — useful polish that is neither required nor a reason to delay the task.

For the working-path check, mark a simpler route to runnable output as Recommended. Mark a task meant to produce runnable output as Must-fix when none of its chunks reaches that output.

Every finding names the task or evidence location where possible, the problem, its effect, and the smallest planning change that resolves it. Mark assumptions and blocked checks explicitly. If the evidence does not support a change, do not manufacture one.

## Output

Packet files live at `.agent/reviews/<task-slug>.<model>.md`, where `<task-slug>` is the stable slug from the resolved progress task record and `<model>` is `claude` or `codex`. Both models derive this path the same way from the same task record, so no discovery step is needed to find the other's packet.

Write the independent-review packet to that file. Keep empty sections explicit with `None.` or `None found.`:

```markdown
## Task review

- Resolved task ID: `<task-id>`
- Task slug: `<task-slug>`
- Updated at: `<updated_at>`
- Verdict: `Ready as written` | `Changes requested`

## Must-fix findings

- **[M1]** `<path>:<line>` — <problem>. Effect: <impact>. Change: <smallest planning change>.

## Recommended findings

- **[R1]** `<path>:<line>` — <problem>. Effect: <impact>. Change: <smallest planning change>.

## Nice-to-have ideas

- `<optional improvement>`.

## Evidence checked

- **Repository truth** — <paths, commands, or current patterns checked>.
- **Contract and boundary** — <result>.
- **Acceptance and verification** — <result>.

## Assumptions and blocked checks

- <assumption or blocked check, with what would settle it>.

## Next step

<If ready, accept the task and begin its approved implementation boundary. If changes are requested, update the task and repeat this review.>
```

After writing the file, report a one-line-per-item summary in chat instead of repeating the packet content:

```text
Reviewed `<task-id>` (`<updated_at>`) → <verdict> — packet: `.agent/reviews/<task-slug>.<model>.md`
- [M1] <one-line summary>
- [R1] <one-line summary>
```

Report consolidation results the same way: one line per finding decision, plus the resolved task and the task edits made. No packet file is written for consolidation itself; the edited task is the deliverable.

```text
Consolidated `<task-id>` (`<updated_at>`) — packets: `.agent/reviews/<task-slug>.claude.md`, `.agent/reviews/<task-slug>.codex.md`
- [M1] <accept|combine|refine|reject> (<own packet|peer packet>) — <one-line reason>
- [R1] <accept|combine|refine|reject> (<own packet|peer packet>) — <one-line reason>
Task edits: `<task-id>` — <what changed through the progress CLI>, or `None.`
```

## Attribution

The grouped rejection and recurring-pattern guidance adapts ideas from `danium/lateral-thinking`, MIT licensed.
