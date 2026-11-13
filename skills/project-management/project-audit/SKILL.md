---
name: project-audit
description: >
  Use this skill when auditing a project for setup drift, stale generated output, missing diagnostics, command-safety gaps, or agent-readiness issues, or when creating a missing root AGENTS.md. Covers agent-run registrations, global doc-paths and friction commands, progress handoff health, validation commands, and generated/source boundaries.
---

# Project audit

Audit project agent-readiness and maintenance drift. Default to findings and recommendations, not implementation. The one exception is creating a missing `AGENTS.md`, described below.

## Scope

Audit:

- project instruction health (`AGENTS.md`)
- project command registrations (`agent-run`)
- globally installed `doc-paths` and `friction` commands
- diagnostics discoverability and command safety
- generated/source boundaries
- Progress handoff quality when multi-session work is active
- setup drift after this configuration repo changes

Do not turn this into broad code-quality review. Use `project-review-worktree` for code diffs and the auditing guide in `accessibility` for UI/WCAG audits.

## Startup

Read in order, stopping when you have enough context:

1. `<project-root>/AGENTS.md`
2. `agent-run list --json`
3. `progress next --json` for the active task, when the project uses progress
4. The handoff from `progress context get --task <task-id> --json` for the task returned by `progress next`, or from `PROGRESS.md` in a project without progress, when active work or session continuity is part of the audit

If agent-run has no registrations, inspect `AGENTS.md`, package scripts, and ordinary docs, then use `agent-run detect --json` to preview likely commands.

## Missing project instructions

If `<project-root>/AGENTS.md` is missing, create it at the project root. Include sections for purpose, functionality, tech choices, architecture notes, and gotchas: durable facts, standing conventions, and traps a newcomer would get wrong. Take project context from package scripts and ordinary docs, and leave out anything they don't confirm. Creating `AGENTS.md` does not need a plan first.

During an audit, report the missing file as a finding and recommend creating it.

## Tooling checks

`doc-paths` and `friction` are installed globally with `uv tool install`.

Check the global commands with `command -v doc-paths` and `command -v friction`.

Use `agent-run run <name> --json` for a registered check. Use `agent-run run --json -- <argv>` only for a one-off check, and keep manual-only commands with the human.

Compare generated files with their sources when the project has generated output. Treat mismatches as high priority: review may target stale output.

## Findings

Lead with findings ordered by risk:

- **High** — unsafe commands, missing project command registrations, generated/source mismatch, stale diagnostics, broken setup scripts
- **Medium** — incomplete project instructions, missing progress handoff for active multi-session work, stale generated paths, unclear package manager/runtime facts
- **Low** — minor wording drift, convenience tooling not installed, non-blocking docs gaps

Each finding includes:

- exact file or command involved
- why it matters for future agents
- concrete fix

## Output

Use this shape:

```markdown
Findings

- [High] <path or command>: <problem>. Fix: <action>.

Checks run

- `<command>` — <result>

Recommended next step

<one concrete action>
```

If no issues found, say so and list checks run. Do not invent improvements.
