---
name: dependency-upgrades
description: >
  Use this skill when a project task names a package, its current version and its target version, and asks you to upgrade it and adopt worthwhile changes across those releases. For supported @lewishowles packages, use library-releases to research releases and project usage, then return here to adopt and verify changes. Do not use for a version survey without an approved upgrade or for patch-only maintenance without adoption work.
---

# Dependency upgrades

Upgrade one package from a named version to a named version, then adopt the changes that improve this project. For a supported `@lewishowles` package, use the library-releases skill's **Survey and adopt updates** guide only to gather releases and search project usage. Stop its audit at this chunk's to-version, then return here to adopt, verify and report the upgrade.

Queue upgrade tasks by running `dependency-upgrades` in the project folder. Use `--dry-run` to preview them.

## 1. Gather the releases

1. Confirm the from-version in the package's dependency declaration and lockfile, then bump the package to the to-version with the project's package manager. Use the supplied from-version and to-version as the release investigation's bounds, even if the lockfile resolves a different version after the bump.
2. Read every release note, changelog entry and migration guide between the two versions, in order. For a supported `@lewishowles` package, follow the library-releases guide's release inspection through the specified to-version. For other packages, start with the package's own changelog and documentation in `node_modules`; use upstream release pages when local material is incomplete. If a release in the range has no usable notes, say what is missing and ask for the source before claiming a complete audit.
3. Treat any bump before `1.0.0` as possibly breaking. Record changed defaults, removed APIs and required migration steps as well as improvements.

## 2. Find where each change applies

List the new APIs, options, rules, performance, bundle-size, accessibility and security improvements, bug fixes, deprecations and patterns the maintainers now recommend. Search the project's relevant source, tests, configuration and project-owned generators in two passes. For a supported `@lewishowles` package, use the library-releases guide's actual usage search.

1. **Required changes:** Find removed or changed items that affect what the project uses, and record the migration each needs.
2. **Opportunities:** For every new or improved item in that list, ask whether it could replace, simplify or improve something the project does now, including setup inherited from shared packages, or catch a problem it currently misses. Search for local workarounds that a fix or built-in feature makes unnecessary. "Not currently used" does not answer this question. Record the affected place and concrete gain, or why the item cannot help this project.

## 3. Decide and adopt

Make required migration fixes first, including replacements for APIs removed in the target version. For optional changes, exclude experimental or unstable features even if they are faster or replace deprecated usage. Adopt an improvement from the opportunities pass only when it gives this project a concrete benefit, such as removing deprecated usage or custom code, fixing a bug it hits, or improving performance, bundle size, accessibility or security. A maintainer recommendation points to a possible benefit but does not justify a change on its own.

Skip cosmetic renames, alternative syntax with no gain, and rewrites of working code solely to use something newer. Explain any opportunity you defer because it needs product judgement or would alter intended behaviour. Keep optional improvements in the upgrade chunk when they can be implemented and verified safely there. Add independently substantial improvements as follow-up chunks or list them for whoever owns the task records. Do not silently drop them.

## 4. Verify and report

Run the project's relevant checks after the final edits. Report the versions, release range inspected, required fixes, adopted improvements, follow-up chunks, and checks with their results. Answer the opportunities pass for every new or improved item from step 2: give the place and gain, or explain why it cannot help. Give an affected path and reason for each deferred improvement, and say explicitly when release evidence or verification remains incomplete.
