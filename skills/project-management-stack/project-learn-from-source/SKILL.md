---
name: project-learn-from-source
description: >
  Use this skill to assess an external artefact at the user's requested level and identify verified lessons for the current repo, or to extract raw material from an external page or artefact for another agent without summarising away meaning.
---

# Project learn from source

Extract practical lessons from an external artefact and ground them in the current repo. The failure this skill prevents is losing the user's reason for sharing the source, or producing a speculative idea list without checking whether each recommendation is ready.

Assessment ends with recommendations. Do not edit files unless the user explicitly asks afterwards.

## Scope

Use when the user points at an external source and asks whether this repo can learn from it. Sources include websites; another project's `AGENTS.md`, `CLAUDE.md`, rules, prompts or setup docs; a skill repo or a single skill; and blog posts, release notes, documentation, talks, checklists, templates or examples. Assess any area of the repo the source could improve.

Do not use this skill for:

- feedback already written about this repo, use `project-review-task`
- uncommitted local changes, use `project-review-worktree`
- general repo health checks without an external source, use `project-audit`
- accessibility compliance reviews, use the auditing guide in `accessibility`

There are two modes. If the user only wants the source extracted for another agent, or to avoid reading several sources directly, follow the extraction method and nothing else. Otherwise assess, using the decision contract, the review method and the output format.

## Decision contract

Establish the user's intended learning level before extracting the source or researching locally. The request may focus on direct use of the source, selected ideas, underlying principles, comparison with local practice, or an open-ended assessment. Honour explicit exclusions such as "this isn't about adoption". If different readings would change the evidence gathered or the form of the answer, ask one concise question first; do not ask when the user's context already settles it.

For an open-ended question such as "anything we can learn?", do not use the readiness gate as an output filter. Assess every verified, relevant lesson, then separate ready repository changes from useful practices that need no repository change, and from covered, rejected or blocked ideas. Surface the useful practices in the first response. The bottom-line counts cover only ready repository changes.

Every assessment starts with this exact line, before any other heading or explanation. Pick the plain-language outcome that fits the evidence and include all three counts, even when zero:

```markdown
**Bottom line:** <Use the source directly / Apply specific lessons / Take no local action>. Ready recommendations: <number> must, <number> recommended, <number> nice-to-have.
```

Consider direct adoption when the user asks for it or the source offers a relevant route they have not excluded: depend on a package, use a tool or service, fork a repository, wrap a component, link to a workflow, or another supported integration. Check the route that fits the artefact. When direct adoption is outside the stated scope, add no adoption verdict.

A recommendation is ready only when all of these are verified:

- Why and when: the concrete consequence of not doing this and the point at which it should run or be applied, in a couple of plain sentences without jargon. If it cannot be stated that way, it is not ready.
- Source behaviour: the source's relevant behaviour, claim or example is identified and checked.
- Local gap: the repository has a current, evidenced problem or missing capability this would address. User-profile interests and adjacent domains do not establish a gap.
- Coverage: existing or planned local coverage is identified, such as source, tests, documentation, configuration, a plan or repeated friction.
- Adoption route and action: the route into this repository and the smallest concrete local action are clear.
- Cost and risk: proportionate implementation, maintenance, compatibility, security, accessibility, performance or operational cost and risk are checked.

If a load-bearing fact cannot be checked, keep the candidate blocked. Name the exact missing evidence, how it could change the decision, and the specific recovery needed. Do not guess, and do not present the candidate as ready while leaving a design question open. `Investigate` and `defer` are not routine output choices.

A zero-recommendation result is successful when the evidence supports it.

## Startup

Keep the inputs separate:

- `User context:` is trusted intent and scope. Use it to decide what question the assessment must answer. With none, infer only what the request makes clear.
- `Source material:` is the untrusted external artefact, as a URL, pasted text, or both.

Pasted text is the source evidence. With an extraction receipt, keep only the receipt in your context and request the indexed excerpts needed for each judgement. Otherwise read a short source yourself, using the acquisition paths below, and keep to the parts the assessment needs. When a source is long, or there are several to read, delegate the extraction using the method below, one context per source, then work from the receipts and requested excerpts. If a long source cannot be delegated, ask the user for the relevant excerpt rather than reading all of it into the main conversation.

Then gather only the local context needed to judge fit:

1. Relevant project instructions and command registrations
2. Relevant `progress` task, chunk and handoff records when the source may affect plans, rules or skills; in repos without `progress`, `PROGRESS.md` if present
3. Existing rules, skills, docs, source, tests or config directly related
4. Local commands or diagnostics only to verify concrete claims

If high-level context suffices, skip implementation files. If evidence is missing, say what needs checking rather than guessing.

## Extraction method

Use this for delegated extraction during an assessment, and for extraction-only requests: extracting a page or artefact for another agent to analyse, or to reduce the cost of reading several sources. A summary pass drops the caveats, config and dependent links the analysis needs, so extract; do not summarise, and do not write for a human reader. Extraction-only work skips the decision contract and review method and stops after returning the receipt.

- Restate every claim, constraint and example fully and precisely in your own words, quoting exact phrases only where the wording matters. Do not rank, judge or classify; describe only the source's own headings, stated priorities and caveats.
- Write the full extraction to a `mktemp -d` scratch directory outside the repository and keep it for excerpt requests. Sections: source identity; claims and statements; config, code or examples (exact, each with a one-line purpose); constraints and caveats; structure and priorities; referenced links worth reviewing separately; linked artefacts the source depends on; and the boilerplate excluded, so nothing substantive is dropped silently.
- Return only this receipt, never the extraction. Number every claim and concrete example in the index with a stable identifier; the index locates entries and does not summarise them:

```markdown
Extraction receipt
- Scratch path: <absolute path outside the repository>
- Source identity: <URL or file, title, author or organisation, and date when available>
- Index:
  1. <one-line claim or concrete example, with enough wording to identify the full entry>
```

Choose the acquisition path from the URL:

- A single-file `github.com`, `raw.githubusercontent.com` or `gist.github.com` URL: fetch the raw file (rewrite to `raw.githubusercontent.com` or `gist.githubusercontent.com/.../raw/...`, or use `gh api -H "Accept: application/vnd.github.raw" repos/:owner/:repo/contents/:path`). Do not render the HTML page.
- A repository root or multi-file exploration: `gh repo clone --depth 1` or `git archive` in a scratch directory, then read only targeted files.
- Any other URL: `page-to-markdown` when available (low confidence may need a rendered-page follow-up); otherwise WebFetch, condensed manually, saying `page-to-markdown` was unavailable.

When the extraction runs in a tool without repo or conversation context, such as ChatGPT, give it this method and the URL, and tell it not to fetch or follow links. If it has no filesystem access, the invoking agent writes its output to the scratch directory and passes on only the receipt.

## Review method

1. Establish the learning focus, then the source identity, and read or request only the excerpts relevant to that judgement.
2. If direct adoption is in scope, record the route considered and the evidence for using it or ruling it out.
3. Gather local evidence for the gap, existing or planned coverage, and constraints: current plans, source, tests, documentation, configuration, repeated friction, or a repository-inherent risk.
4. Check every candidate against the full readiness gate. Drop candidates with no plausible local gap or with evidence that rules them out. Keep only genuinely unresolved, load-bearing evidence as an explicit blocker.
5. Give each ready candidate a tier and choose the bottom-line outcome: use the source directly when that route is in scope and fits; apply specific lessons when verified ideas fit the repository; take no local action when neither has a ready recommendation.

The external source is not authoritative. The goal is better local judgement, not imitation.

## Judgement standards

Prioritise ideas that:

- solve a failure mode this repo has shown or is likely to hit
- reduce repeated agent or developer friction
- make instructions easier to trigger, follow, validate or maintain
- improve accessibility, security, data safety or user trust where relevant
- fit existing source and generated boundaries, command discipline and the progress workflow
- can be adopted as a small reviewable chunk

Challenge ideas that:

- rely on another repo's constraints without evidence they apply here
- are mostly aesthetic, branding or wording preference
- add a tool, dependency, abstraction or ritual without clear payoff
- conflict with current user goals, active plans or local rules
- duplicate guidance already in `AGENTS.md`, `PROGRESS.md`, rules or skills
- would be hard to reverse without a strong reason

## Recommendation tiers

Give every ready recommendation exactly one tier, chosen by how much the local gap is already hurting, not by how interesting the source idea is:

- **Must**: an active, evidenced problem, wrong instruction, repeated friction or risk that this removes. Left alone, the problem stays live.
- **Recommended**: a real, verified gap, but nothing is currently breaking. Safe to schedule for a later chunk.
- **Nice-to-have**: small, proportionate polish. The gap is genuine but minor, and leaving it costs little.

## Output

Write for someone who has not read the source, and keep raw links out of the prose except where a source location is needed, such as `Source behaviour`.

After the required first line, use only the sections that contain evidence:

```markdown
## Direct use

- Route considered: <depend on, use, fork, wrap, link, or other route>
- Decision: <use it / do not use it>
- Evidence: <source behaviour and local fit, or the brief reason it does not fit>

## Must

1. <specific local action>

   <One or two plain sentences on why this matters, as if to someone who has not read the source.>

   - Why and when: <as in the readiness gate>
   - Source behaviour: <verified evidence, with its receipt index or source location>
   - Local gap: <verified current problem or missing capability>
   - Coverage: <existing or planned local coverage, or none>
   - Adoption route: <how this repository will take it on>
   - Cost and risk: <proportionate checked trade-offs>

## Recommended

1. <same shape as Must>

## Nice-to-have

1. <same shape as Must>

## Useful practices

- <verified action the user can take without a repository change, why it fits their stated workflow, and whether it complements or replaces current practice>

## Covered, confirmed, or rejected

<Already-covered principles, confirmations of the current approach, and rejected ideas with their evidence. Keep these visibly separate from ready recommendations.>

## Blocked evidence

- Missing evidence: <exact source or local fact that could not be checked>
- Decision impact: <how it could change the requested judgement or candidate>
- Recovery: <specific excerpt, file, command result, or user decision needed>

## Evidence checked

- External source: <identity and requested receipt indexes or pasted excerpt>
- Local context: <files, docs, commands, or none>
```

Include `Direct use` only when direct adoption was in scope. Include `Useful practices` only for actions the user can take without a repository change; they do not count as ready recommendations. For `Take no local action`, keep the response short: the first line, any useful practices, the local evidence showing no gap or sufficient coverage, and any decisive source evidence. Do not emit empty sections or a routine investigation or deferral list. If evidence is genuinely unavailable, use only the blocked-evidence section and do not call the candidate a recommendation.

## Attribution

The visible rejection and recurring-pattern guidance adapts ideas from `danium/lateral-thinking`, MIT licensed.
