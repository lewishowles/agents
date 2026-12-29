---
name: project-plan-task
description: >
  Use this skill when the user raises an unsettled idea, or when adding work to a progress CLI plan, splitting a task into chunks, planning commits, or preparing an implementation proposal. Covers placement, releases, chunks, dependencies, and handoffs.
---

# Project plan task

## Discuss the work

Discuss new work whose approach is unsettled, including ideas raised in chat and tasks titled `Needs planning:`. Skip discussion for routine fixes with clear behaviour or steps already approved within scope. Reopen it for a new consequential requirement.

Before asking anything, check whether the repository or the existing records, including decisions and discoveries, already answer it. Before writing records, ask all remaining known questions whose answers could change requirements, scope, observable behaviour, an important trade-off or a dependency. Group them by dependency and ask every question whose prerequisites are settled. Recommend a default the human can accept with “yes”. Ask a further round only when an answer unlocks a known question or reveals a new consequential unknown. Choose routine defaults and state them alongside the assumptions you carry forward.

For consequential work, establish who has the problem, what success looks like, which assumption would cost most to get wrong and what could test it earliest. For deadlines, ask whether the date or scope is fixed and what could be dropped first. For production changes, plan deployment, observation, support and reversal. For complex work, you may propose two or three approaches with trade-offs and wait for a choice before writing records. Skip this for obvious, single-file or already-decided work.

If the work may span repositories, identify the main repo, auxiliary repos, their relationships, validation owner and landing order before adding the task. Start with local evidence. Search every consumer repo before moving a shared path. A file that takes effect as soon as it is saved, such as a sourced shell script, must not refer to anything that exists only in a task worktree. Use one lookup tool suited to the dependency question. Follow `code-lookup` for broad questions and stop once the affected files are known. If the repo set is unclear, ask before expanding the working set and record the decision request. Get explicit approval before cloning, adding, editing, pushing, opening PRs or running remote or networked commands in another repo.

For optional risk triage before planning, compare recent Git churn (`git log --oneline --since="1 month ago" -- <path> | wc -l`), file size or function count, and how many callers depend on the code (scoped `rg -w` or codebase-memory). Flag files high on two or more signals for a task discovery when you record the plan. Skip triage for routine, single-file or familiar work.

## Shape the task

Define the first usable version as the smallest observable end-to-end result the human would use, including any deliberate manual steps. For a small fix, use the fixed behaviour. Order the first chunks to deliver it.

Keep one coherent outcome and one primary review question per task. Treat each active task as an execution boundary. Keep the implementation steps of one feature as chunks in one task. Split off independently schedulable features, decisions or dependencies. Split work that needs a separate review decision about public behaviour, packaging, release, unrelated docs or another independently verifiable outcome. Keep documentation with the interface it explains. Inventory only the substantive concerns the agreed outcome needs. Combine concerns in a chunk only when separate reviews would be misleading.

For code work, check the code being extended for the code-style split signals. Plan to restructure first when that code has a structural problem. For a new capability, name the code you checked for reuse, extension or replacement of the proposal. Include a neighbouring repo only if it is likely to have the capability. If the capability already exists, give a substantive reason to implement it again.

Use [How much to test](../../testing-stack/test/references/planning.md#how-much-to-test) when planning a chunk that adds or changes tests. Before proposing or planning user docs, use [Documenting a change](../../writing-stack/writing/references/documentation.md#documenting-a-change) to decide whether readers need them. Use the guide to choose the page section and revisit the placement of any docs the work extends.

### Review-size gate

Give each chunk and its commit one primary review question, focused verification and only directly required supporting changes. Split if a reviewer could reasonably understand, accept or reject a part independently, even within one file or when adding a chunk mid-task. Name each chunk and planned commit for its behavioural outcome. Number them only if the human asks.

Size each chunk for one session including one round of review fixes. Split a chunk likely to need more rounds, or explain in its description why it cannot be split. Use three substantive files as a soft ceiling based on review effort. A substantive file carries logic, tests or prose that needs review. A one- or two-line registration, import or config value does not count. Split dense files by behaviour. Broad outcomes such as “complete component” pass only when the change is genuinely small.

Keep sibling scopes disjoint. When splitting a coarse chunk, narrow or replace the original. An intermediate chunk can deliver part of a feature if it is internally consistent and has focused verification. Keep the task active and present or release the feature as complete only once all required chunks are complete.

### Three-chunk limit

Before proposing another chunk, count the completed chunks since the task started or since the latest decision approving a smaller plan. If three or more are done and the chunk marked to deliver the first usable version is still unfinished, stop and propose a smaller plan: the shortest path to that version, with the remaining extras parked as separate tasks. Change no records and start no further chunk until the human approves it. Then park those extras, record the approval as a task decision and mark only the chunk that will deliver the first usable version. Tasks without a `First usable version:` line are exempt until replanned.

### Early-version checking

Before choosing checks for work towards the first usable version, read the project's root `AGENTS.md` for `Human using the tool: not yet (<date>)` or `Human using the tool: yes (<date>)`. Ask only if that line is missing, then add it. Change it only when the human says they have started using the tool for real work.

Use early-version checking while working towards a recorded `First usable version:` when the project says `Human using the tool: not yet`. Test the main path the human takes every time, keep existing checks and code quality standards, and run one review pass. Fix correctness and code quality findings and have the fixes reviewed. Park optional extras and polish as separate tasks. Use full checking in all other cases and resolve every actionable finding before presenting the chunk for acceptance.

## Implementation proposals

Name each new public API the human will use. Include framework APIs, internal types or mechanisms only when the human needs to choose between them. If a named function has two jobs, split it or drop one. Update file lists and bookkeeping in the records yourself and leave them out of the proposal. A numbered question cannot approve a proposal. Wait for the human's reply approving it.

For a bug fix that needs approval, open with **Cause**, **Fix** and the **Rejected** alternative from the global rules. Stop there for a small fix. Otherwise use this layout without a preamble or closing recap.

1. The task's plain title, then the chunk's plain title on its own line, without IDs. Use one short name when there are no records.
2. `After this you can: ...` names what the human will see or do once the chunk lands. Internal progress does not count. On the next line, `Original goal: ... / Added since: ...` quotes the task's `First usable version:` line or its done-when list, then names each extra the human approved after planning, or `nothing`. Without records, use the original request and any later additions.
3. **What we'll do** gives short, plain steps, with a file in brackets where helpful. Give each noticeable change beyond the main goal its own step and ask about it if there is a real choice. Explain a step separately only if it would otherwise look odd. Include a small text sketch for a visible layout change.
4. **How it's organised** gives one short line for code changes, naming the parts and their jobs.
5. **Why** explains what the human gets from the approach.
6. Include only sections that apply, in this order. **Changes from the plan** names changes to the task's promise or nearby work with the same purpose as options with a recommendation. **Manual steps later** names each action and when it is needed. Keep this section in plain words. Give exact commands and code blocks only when the step is due. **Over to you** asks for decisions or anything else needed before approval.

## Record and review the plan

Before creating or changing plan records, including a parked or discovered task, read [Recording a plan](references/recording-a-plan.md).

When a discussion covers several tasks, record each one in queue order before planning any one in detail. Mark unfinished plans `Needs planning:`. When planning one task in full, record the split rationale and every known chunk in the same pass, with decisions first and mechanical work last. Add later chunks only when their boundary was genuinely unknown.

Stop for review after fully planning one task. Give its plain title and ID, the title of each chunk created, and every task still titled `Needs planning:`. Keep the full records in Progress. Ask only whether the order and split look right. Save verification commands and suggested commit messages for the closing message. There, report agent check results and give the human only the commands they need to run. Say the plan is updated only once each discussed task has a record.

If the human challenges a record or answers a decision, fetch only the affected task and update it through the CLI. If the CLI cannot represent the change, stop and ask. Remove `Needs planning:` only after the task passes the planning-quality gate and the human reviews it. Wait for approval before implementing. Plan review and implementation proposal approval each still apply where required.

### Discovered-work rule

Keep new work in the current chunk only if it answers the recorded review question. Give cross-cutting or unrelated implementation its own chunk, or its own task if independently schedulable.

Queue a separate task relative to the current task, or the one just worked on. Put it before that task if it blocks the work, directly after if it builds on or fixes the files or behaviour touched, and in the same release if it belongs there. Otherwise place it by value against the existing queue. Before creating or changing the task, read [Recording a plan](references/recording-a-plan.md). This applies at the tool-call limit as well. Set placement with `progress task move` using `--before` or `--after`, and `--release` where applicable. State the position and a one-line reason in the handoff or closing message.

Create a separate task for each optional idea left for later as soon as it arises, after reading [Recording a plan](references/recording-a-plan.md). Do not list the idea inside the current task. Park it with `progress task park <id> --json` without asking or assigning a queue position. Name it and give its ID in the message where you park it.
