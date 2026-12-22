---
name: human-friendly-cli
description: >
  Use this skill when designing, reviewing, or extending CLI commands. Covers discoverable, restrained human-first CLIs that also work well for agents.
---

# Human-friendly CLI

Design CLIs for people first: clear, structured, restrained, discoverable, predictable. These make CLIs reliable for agents too.

## Core contract

A user who's never seen the command can discover available actions, valid values, likely next step, and failure reason without reading source.

## Command shape

- Use short, stable verbs such as `list` or `describe` so people can guess the command. Lead with a noun only when several nouns share verbs, so people can find all the actions for one thing together.
- Use the same flag name for the same purpose across commands so people can reuse what they learn.
- Prefer explicit arguments and flags, including repeatable flags or named fields such as `--field NAME=value`, so everyday input needs no hand-built JSON or nested shell quoting.
- Offer `--json` output so scripts can read results without parsing human output.

## Discovery

- A tool with several commands prints root help to standard output and exits 0 when run bare, so exploring the tool succeeds. A tool with one job and no required input does that job when run bare, saving an unnecessary step, but only if the job is safe to run by accident. If it deletes or replaces anything, or is hard to undo, a bare run shows help or a preview instead, so exploring a clean-up tool cannot delete files. End a preview with the command that does the job, so people know how to go ahead.
- Support `--help` at the root and for each command so people can find instructions from where they are.
- Expose available names or IDs through commands such as `list` and `describe` when people would otherwise have to guess.
- Use `--dry-run`, `preview`, or `doctor` where people need to see what will change or find a problem before a command fails late.

## Help text

- Order root help as the name, a one-line summary, Usage, Commands, Options with defaults, Examples, and a pointer to `<command> --help` so newcomers can find their next command. Group commands by job once the list is hard to scan. Help for a command that has no subcommands lists Arguments after Usage, where root help lists Commands, so people can see what input it takes. Leave out any section that does not apply, so nobody meets an empty heading.
- Mark required inputs and repeatable options, list accepted values, and describe computed defaults in words so people can predict what happens without decoding a template placeholder.
- Put the common path first, with a realistic, shell-safe example for each command in its own help so people can try it. Where available, show how to run interactively or without prompts, and identify human output as the default and `--json` as structured output, so people can choose the right mode.
- Use `ui.help({ title, tagline, usage, sections, examples, hint })` from `@lewishowles/cli-style` 0.19.0 or later for a consistent layout; earlier releases do not have it. Pass usage and examples as strings or arrays of strings without a prompt prefix, since the renderer adds the dimmed `%` itself. Pass Commands, Arguments and Options as `{ heading, rows }` entries in display order, and use `{ term, description, annotation }` rows with defaults in `annotation` so they are easy to spot.

```text
shelf
Keep a catalogue of the books you own.

Usage
  % shelf <command> [options]

Commands
  add <title>  Add a book to the catalogue.
  list         Show the books in the catalogue.

Options
  --file <path>  The catalogue to use. (default: shelf.json in the current
                 folder)
  --json         Print one JSON result for scripts.
  -h, --help     Show this help.

Examples
  % shelf add "The Hobbit"
  % shelf list --json

  Run shelf <command> --help for a command's arguments and options.
```

## Mistakes

- For an unknown command or option, quote the supplied name and suggest the nearest valid name when there is a close match, so people can correct a typo without guessing.
- If a value falls outside a fixed set, name the rejected value and list the accepted ones so the next attempt can succeed.
- Ask for missing required input in a terminal so people can finish the command. Without a terminal, name the missing input in an error and show how to supply it so a script can recover without waiting for a reply.
- Import `errorBlock` and `hint` from `@lewishowles/cli-style`. Take their options from the stream that will show the error, with `const { options } = createCliStyle({ argv, env, stdout: stderr })`, so an error redirected to a file contains no colour codes. Call `errorBlock(title, lines, options)` and `hint(text, options)`, then write the returned strings to standard error with a blank line between them so the next step stands apart from the mistake. Reserve `ui.print` for standard output so errors stay out of the tool's results.
- Keep the error short and use the hint to point to the relevant root or command `--help` invocation so the full help does not push the mistake off screen. When there is a close match, start the hint with the corrected command so people can copy it and carry on. Include any arguments the person typed, and put shell quotes back around those that need them, because the shell removes the originals. Exit with the code reserved for usage errors so a script can tell a mistyped command from a run that failed.

For `shelf lsit`:

```text
▌
▌  × Error: Unknown command
▌  "lsit" is not a shelf command. Did you mean "list"?
▌

i Hint: Try shelf list, or run shelf --help to see every command.
```

## README

- State the tool's purpose and requirements, give a quick start that works from those prerequisites, and link to guides so newcomers can get a first result and find longer walkthroughs.
- Point to `--help` for current options instead of pasting help output that can go stale. Keep exact JSON fields, error codes and exit codes on one linked reference page so script authors have one place to check the contract.
- Follow the `writing` skill for general README guidance so the quick start fits the rest of the documentation.

## Output

- Readable, scan-friendly, restrained human output.
- Use headings, tables, status rows, panels to clarify structure.
- Success: focus on what changed or what's next.
- Never use colour as only signal.
- Avoid noisy banners, decoration, or repeated prose.

## `@lewishowles/cli-style`

Use `@lewishowles/cli-style` for terminal output unless constrained. Don't hand-roll ANSI codes, tables, panels, colour, or terminal detection.

```js
import { createCliStyle } from "@lewishowles/cli-style";
const ui = createCliStyle({ argv, env, stdout });
```

- Commands never print. Return structured result.
- Only terminal layer builds `ui` and renders result for people. Separate JSON renderer turns same result into `--json` output.
- Interactive commands receive question-asking function, not whole `ui`.
- Why: commands stay testable with plain data, and human and JSON output come from same result.
- Use library helpers for colour, tables, panels, status rows, cancellation.
- Keep colour optional and non-TTY compatible.
- Inject `argv`, `env`, `stdout` explicitly for deterministic test output.

## Agent use follows human use

Don't create separate agent-only CLI unless normal CLI can't expose the action. Prefer constrained commands over prompts, `--help`/`list` over searching, `preview`/`doctor` over trial-and-error, structured output via `--json` not input. Test whether normal CLI can be clearer for humans before adding agent mode.
