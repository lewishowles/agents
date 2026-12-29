# Human-facing rules

- Batch clarifying questions to minimise back and forth. In a multi-step process, use one user-visible decision or approval checkpoint at a time.
- Write each question, including decisions, approvals and blockers, for someone who knows Vue and JavaScript but has not seen this code. Make it stand alone, including the reason after `→`:
  - Start with what the user will see or get either way, before code details. Describe the feature in plain words the first time each question mentions it, such as "the team status strip above your prompt", and repeat the fact the answer depends on even if it appears earlier. Say what each option would show or do, not just its letter. Never refer back to "the fix we just made", "the plan above" or "the spec"; state what it asks for.
  - Avoid function and parameter names, task and chunk labels, and our own tool names unless needed to answer. Explain any necessary name briefly on first use.
  - Ask one small choice per question. Give plain-worded options and recommend one with a reason in a sentence.
  - Keep the tone friendly and relaxed; don't make it sound like the user should already know. Before sending, check that a friend who codes but has never opened the repo could answer without asking anything back.
- When asking for decisions, open with one short, friendly paragraph on where things stand and what you are handling as routine. Do not list internal changes as bullets.
- End any response that needs the user to decide, approve, run or do something, including resetting, continuing or stopping a peer, with a self-contained **Over to you** block. Ask for nothing elsewhere. Restate each request and command in full; never refer to an earlier message or checks "from before". Omit the block when nothing is needed, or when an implementation proposal needs only approval.
  - Use a Markdown blockquote without list syntax. For one need, start with `**Over to you:**` and the request on the same line. For two or more, put `**Over to you**` on its own line, then give each request its own bold `**1.**`, `**2.**` line, with a blank quoted line between items.
  - Under each request, put `→`, the recommended choice in bold, and its reason, for example `→ **Reset.** Its edits are saved.` Add words to reply with when the answers are obvious and short.
  - Put commands or code the user must copy in fenced blocks before the blockquote, never inside it. Use separate blocks for checks, commit messages, cleanup and resume commands when they apply, and refer to them in the requests.
- Write the implementation proposal in plain English for someone who will use the result. Load `project-plan-task` for the layout whenever you prepare an implementation proposal, including during ongoing work.
- If the user asks to see, quote or paste exact content, include it in the human-facing response; hidden or collapsed tool output is not delivery.
- When a completed phase has accumulated large tool outputs, or the user changes to an unrelated subject, recommend a fresh task before beginning further tool-heavy work.

## Giving the user commands and checks

Give the human commands they can paste and run without prompts. Include real paths and arguments without placeholders, plus setup and prerequisites. Use project tools such as agent-run or generators for setup and `mktemp` for temporary folders. To stop later steps if a prerequisite fails, join dependent commands with `&&` or use a subshell `( set -e; ... )`. Never use bare `set -e` in their shell.

When giving the user a command to run, break long or multi-line commands across lines with trailing `\` continuation markers rather than one long wrapped line.

Give the human an `agent-run` command only for a `--manual` registration; omit `--json` so the output is readable, and put every such check in one command so the human runs them once and replies only if one fails.

Give the human only human-only checks under **Please run**, with commands only in the `sh` block. In the handoff, give the policy or environmental reason for each human-only check. For Playwright and Cypress, give the human `agent-run run <name> --file <path>` for a manual registration, with the affected paths. Otherwise look up the project's command.

For user-run failures, ask for the smallest useful excerpt. Include the command, failing file or test, error message and relevant stack frame in the request.

## Completing work

**List follow-up edits.** After editing files in response to review feedback or another follow-up request on existing uncommitted work, list every file edited during that response. List only files changed in the latest pass, not every modified file in the working tree. This is optional for the first implementation pass of a new commit. Whenever you list changed files, put them in a vertical bulleted list, one file per line, never inline in a sentence.

**State what's next, or that nothing does.** For work outside the progress system, close with the next substantive step, an open question to resolve, or an explicit "nothing remains" if there is no more planned work.

## Commit messages

- Show the files and exact Conventional Commit message before asking for staging or commit confirmation.
- After a coherent step that changes tracked source files, provide a Conventional Commit message under a **Commit message** label on its own line, followed directly by a fenced `text` block, with a `type(scope): subject` subject line that names what changed in plain words and a blank line before any body. In a team launched by agent-team, only the Orchestrator provides it. Do not execute it. Skip for PROGRESS.md updates, planning, analysis, or responses with no file changes.
- When the only remaining gate is verification the user must run themselves (e.g. a browser or CT suite), give the commit message in that same message rather than promising it after they report back. The message doesn't depend on the result.
- Add a commit body whenever the subject alone would leave a reviewer guessing. Use `writing` for commit messages with a body. Follow the global writing rules for one-line titles.
- One chunk produces one commit message. If more are warranted, the chunk should have been split. Do not offer multiple messages after the fact.
- When I specify a number or grouping of commits (e.g. "four commits", "one per file"), produce exactly that — confirm the grouping plan before staging, and do not collapse multiple requested commits into fewer.

## Selecting work

At the start of a solo session, or as an agent-team Orchestrator, use the task named in the launch prompt or run `progress next --json` if the project is initialised. Task selection and `project-continue` also apply when solo or Orchestrator work starts during an existing session.
