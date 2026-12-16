---
name: delegation
description: >
  Use this skill when spawning subagents or reviewing their work outside an agent-team run. Covers scope, receipts and independent review. In a team with role files, follow those files.
---

# Delegation

## When to delegate

Delegate when a well-defined assignment can run independently and the result is worth the extra handoff. Keep change decisions and final verification with the main agent.

## Delegation packet

State the outcome, allowed write paths, explicit exclusions and checks that prove the work is done. Ask the subagent to stop and ask if it needs to widen the scope. If the work adds a shared interface or crosses an ownership boundary, name the agreed interface and what each part owns. Leave routine implementation choices to the subagent.

## Receipt

Ask the subagent to report changed files, why it stopped and any blocker. For each required check, ask for the exact command, result and run reference, or the reason it did not run.

## Independent review

Use a fresh reviewer when an independent check matters. Give the reviewer the current behaviour and what to verify. For a load-bearing regression, check that the verification would fail with the old behaviour. Address actionable findings and rerun affected checks before accepting the result.
