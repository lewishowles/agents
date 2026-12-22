---
name: outside-review
description: >
  Use this skill when the human invokes /outside-review, or when the opening message of `cont --outside-review` asks for it, to prepare an independent review packet for a progress chunk before commit. Guides the agent through review-packet draft, the review brief, sharing checks, and the packet build. Do not use it to mark chunks for review or process reviewer feedback.
---

# Outside review

Prepare a review packet for the chunk named by the human or the opening message. The packet should give an outside reviewer the files and context needed to answer the chunk's review question without sharing the full progress export.

## Draft the packet

1. Confirm the chunk ID. Read the chunk with `progress chunk get <chunk-id> --json`, then read its task with `progress task get <task-id> --json`.
2. Find out which checkout holds the chunk's changes. Run both `review-packet` commands from the project that holds the chunk, because the progress records come from the current folder's project. If the changes are in another repository or another worktree, pass the same `--repo <path>` to `draft` and `build`, where `<path>` is the checkout containing the changes. The Git changes, settings and checks then come from that checkout.
3. If the work is already committed in the repository being reviewed, pass `--base <base>` to `draft`, using the commit just before the work started. Without it, the draft compares with the last commit and misses the committed work.
4. In an agent team, ask the Scout to run `review-packet draft <chunk-id> --json` with any options chosen above and report the brief, manifest, and verification paths and the selected files. The draft runs any checks configured in `.review-packet.toml` through `agent-run`. In a solo session, run the draft yourself.
5. Read `REVIEW.md`, `manifest.json`, and `verification.md` at the paths printed by the draft. Check the selected files against the changed work and the review question. The tool includes changed files, direct imports, related tests and configuration, `AGENTS.md`, and READMEs. It lists direct callers for the reviewer but does not add them to the packet.
6. If a direct dependency needed to judge the work is missing, rerun the draft with the same options and a repeatable `--include <path>` for each needed file. Paths given to `--include` are relative to the repository being reviewed. Use `--force` when replacing an existing draft. Do this before writing the judgement sections, because replacing the draft overwrites `REVIEW.md`.

The tool fills the snapshot, comparison base, changed-file list, the reviewed task's overview and done-when, sibling chunk titles and status, dependency titles, file contents, callers, and omissions. Do not add the full `progress export` or repeat those generated sections by hand.

## Complete and check the brief

In an agent team, the Orchestrator writes these sections using the team's knowledge and runs the sharing check. In a solo session, the same agent does both:

1. **Main review question:** Check the question prefilled from the chunk's `Outside review:` note, or write it when none was recorded.
2. **Summary without client details:** Summarise the task in terms safe to share with the reviewer.
3. **Known limits:** Name limits that affect the review.
4. **What the reviewer can and cannot verify:** Use `verification.md` to say what the reviewer can verify from the packet and what still needs a local or human check. Do not present an unrun check as evidence.

Read the sharing rules in the project's `AGENTS.md`, and in the `AGENTS.md` of any repository chosen with `--repo`. Check the finished brief and selected files for client names or other material those rules prohibit sharing. The tool scans for known secrets and local paths, but it does not recognise client terms. Resolve any sharing issue before building the packet.

## Build the packet

Run this command from the same project folder as the draft. If the draft used `--repo <path>`, pass the same option here:

```sh
review-packet build <chunk-id> [--repo <path>]
```

It writes `~/Downloads/<repo>-review-<chunk-id>.zip` and runs no checks. The build refuses if a selected file changed after the draft; redrafting with the same options and `--force` wipes the written sections, so copy them out first. Give the human the path to the zip. In an agent team, ask the human to paste the outside reviewer's feedback into the Orchestrator pane. The chunk stays open and nothing is committed until the team has worked in the feedback or the human skips the review.
