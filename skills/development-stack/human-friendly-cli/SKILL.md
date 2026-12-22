---
name: human-friendly-cli
description: >
  Use this skill when designing, reviewing, or extending CLI commands. Covers discoverable, restrained human-first CLIs that also work well for agents.
---

# Human-friendly CLI

Design CLIs for people first: clear, structured, restrained, discoverable, predictable. These make CLIs reliable for agents too.

Read [Building a command-line tool](references/building.md) when writing or restructuring a tool, or adding a command.

## Core contract

A user who's never seen the command can discover available actions, valid values, likely next step, and failure reason without reading source.

## Command shape

- Use short, stable verbs such as `list` or `describe` so people can guess the command. Lead with a noun only when several nouns share verbs, so people can find all the actions for one thing together.
- Use the same flag name for the same purpose across commands so people can reuse what they learn.
- Prefer explicit arguments and flags, including repeatable flags or named fields such as `--field NAME=value`, so everyday input needs no hand-built JSON or nested shell quoting.
- Offer `--json` output so scripts can read results without parsing human output.

## Discovery

- A tool with several commands prints root help to standard output and exits 0 when run bare, so exploring the tool succeeds.
- A one-job tool with required input follows the missing-input rule in [Questions](#questions) when run bare, so people can supply the input and scripts can detect the failure.
- A one-job tool with no required input does its job when run bare if it is safe to run by accident. For an unsafe default job, show help or a preview on a bare interactive run. In other modes, follow the `--yes` rule in [Questions](#questions) so scripts cannot mistake a preview for completed work.
- Support `--help` at the root and for each command so people can find instructions from where they are.
- Expose available names or IDs through commands such as `list` and `describe` when people would otherwise have to guess.
- Use `doctor` where people need to find setup problems before a command fails late. See [Writing files](#writing-files) for previews of file changes.

## Help text

- Order root help as the name, a one-line summary, Usage, Commands, Options with defaults and Examples. For a tool with several commands, end root help with a pointer to `<command> --help` so newcomers can find the details of their next command. Group commands by job once the list is hard to scan. Help for a command without subcommands lists Arguments after Usage in place of Commands, so people can see what input it takes. Leave out sections that do not apply, so nobody meets an empty heading.
- Mark required inputs and repeatable options, list accepted values, and describe computed defaults in words so people can predict what happens without decoding a template placeholder.
- Put the common path first, with a realistic, shell-safe example for each command in its own help so people can try it. Where available, show how to run interactively or without prompts, and identify human output as the default and `--json` as structured output, so people can choose the right mode.
- Use `ui.help({ title, tagline, usage, sections, examples, hint })` from `@lewishowles/cli-style` 0.19.0 or later. Pass usage and examples as strings or arrays of strings without a prompt prefix, since the renderer adds it. Pass Commands, Arguments and Options as `{ heading, rows }` entries in the order they should appear, and use `{ term, description, annotation }` rows with defaults in `annotation`. The returned text already starts with the blank line that all human output needs, so do not add another.

## Mistakes

- For an unknown command or option, quote the supplied name so people can see what the tool rejected.
- When there is a close match, start the hint with the full corrected command using the nearest valid name, then point to the relevant `--help` invocation. Keep the arguments the person typed and restore shell quotes where needed so they can copy and run the correction.
- If a value falls outside a fixed set, name the rejected value and list the accepted ones so the next attempt can succeed.
- Import `errorBlock` and `hint` from `@lewishowles/cli-style`. Take their options from the stream that will show the error, with `const { options } = createCliStyle({ argv, env, stdout: stderr })`, so an error redirected to a file contains no colour codes. Call `errorBlock(title, lines, options)` and `hint(text, options)`. Pass a short name for the mistake as `title`, without the word Error because the library adds it, and the explanation as an array of strings in `lines`, because a plain string is not shown. Write the returned strings to standard error with a blank line between them so the next step stands apart from the mistake. Reserve `ui.print` for standard output so errors stay out of the tool's results.
- Keep the error short and use the hint to point to the relevant root or command `--help` invocation so the full help does not push the mistake off screen. Exit with the code reserved for usage errors so a script can tell a mistyped command from a run that failed.

## Questions

- Give every question a flag so people can run the command unattended. Report bad flags before asking anything so a typo cannot send someone through questions for a run that will fail.
- Ask for missing required input in an interactive run so people can finish the command. A run is interactive only when `--json` is off and both standard input and the stream that shows the question are terminals, so a redirected question cannot leave the tool waiting unseen. Otherwise use a default documented in help or name the missing argument or flag, show how to supply it and exit 64.
- Ask all questions before the first write so someone can back out without leaving changes. Escape or Cancel exits 0 with nothing written. Use `confirmationResult` from `@lewishowles/cli-style` to show that the run was cancelled. Ctrl+C at a question exits 130.
- Let small local changes go ahead without confirmation so routine work stays quick. For changes that are hard to undo, require an explicit confirmation or `--yes` so a missing answer cannot authorise the change. If the run is non-interactive and `--yes` is missing, name the flag and exit 64.
- Take secrets through a hidden question, with a flag to read from a file or standard input for unattended runs. Never take a secret as a flag value because shell history and process lists can expose it.

## Writing files

- A command that creates, moves or replaces files offers `--dry-run`, `--overwrite` and `--skip-existing` and lists them in its help so people can preview changes and resolve conflicts. These options are for files in a place the person chooses. Leave them out for a tool's own saved data, such as its settings or cache, so people are not asked about files they did not choose. For changes that are hard to undo, follow the `--yes` rule in [Questions](#questions).
- `--overwrite` explicitly authorises replacing differing files without `--yes`, and `--skip-existing` keeps them. Treat the two options together as a usage error so the tool cannot guess which choice the person meant.
- Check the whole plan before the first write so a conflict cannot leave half the files changed. If an existing file differs and neither `--overwrite` nor `--skip-existing` was given, write nothing, list the blocking files, name both flags and exit 73. Always leave identical files alone so a repeat run changes only what it needs to.
- Run the same checks with `--dry-run`, including the conflict check, and skip confirmation because nothing is written. Use `would-` statuses for planned changes, such as `would-create` or `would-move`, so people can distinguish them from completed writes. End a preview with the command that applies the changes so people know how to go ahead.
- Stop at the first failed write, exit 74 and report every planned file so people can see what still needs doing. Use `created`, `moved`, `overwritten`, `unchanged` for identical files, `skipped` for differing files kept by choice, `failed`, `not-written` for files never attempted, and `exists` for a blocking file. When a move replaces a differing file, use `overwritten`, or `would-overwrite` in a preview, so people can see that a file was replaced. For a blocked or failed write, send the file list to standard error with the error, or with `--json` list every planned file in `error.details.files` with a `path` and `status` for each.

## README

- State the tool's purpose and requirements, give a quick start that works from those prerequisites, and link to guides so newcomers can get a first result and find longer walkthroughs.
- Point to `--help` for current options instead of pasting help output that can go stale. Keep exact JSON fields, error codes and exit codes on one linked reference page so script authors have one place to check the contract.
- Follow the `writing` skill for general README guidance so the quick start fits the rest of the documentation.

## Output

- Start all human output, including help and errors, with one blank line so it stands apart from the command. Show what the command found, warnings, one status per item, totals, then a useful next step, in that order. Leave out empty sections and keep success messages brief so people can spot what changed.
- Import `status`, `rowGroup` and `hint` from `@lewishowles/cli-style` and pass them `ui.options`, so colour appears only where standard output supports it. Pass a warning's sentence as the label, `status("warning", "", { ...ui.options, label })`, because the default label repeats the word "Warning" from the heading. Use `rowGroup` for items, with the status word as each row's label, so the status still makes sense without colour.
- Write results and warnings to standard output so they stay together when redirected. Without `--json`, follow [Mistakes](#mistakes) for errors. Give expected failures a plain message and no stack trace, so people can see what went wrong.
- Show progress on standard error only when that stream is a terminal and `--json` is off, so progress stays out of results, files and script logs. Create the `cli-style` spinner from `createCliStyle({ argv, env, stdout: stderr })` so it animates according to the stream it writes to. Do not start it in any other case, because it still prints plain status lines when animation is off.
- With `--json`, return only `ok` and `data` at the top level on success, with `ok: true`, all results inside `data` and `data.warnings` always present. On failure, return only `ok` and `error`, with `ok: false`. This gives scripts a consistent place to find the result or error.
- Write exactly one JSON line to standard output, including for help, a failed command and a tool that cannot start, so scripts can always read the result. Leave out blank lines, colour and spinner output.
- Give `error` a stable `code` for scripts and a plain `message` for people. It can include `details` for structured information such as the file statuses in [Writing files](#writing-files). The JSON error replaces the error block and hint.
- Give each warning in `data.warnings` a stable `code` and a `message`, plus `file` and `line` when known. Use an empty array when there are no warnings so scripts can always read the field.
- On an unexpected failure, exit 1 and write the stack trace to standard error so it is available for diagnosis. With `--json`, the JSON error still goes to standard output.

`shelf` is an invented tool that catalogues books. This is the output of `shelf import books.csv`. It shows the order to print things in, and `cli-style` sets how each part looks.

```text

Found books.csv
  Books      4
  Catalogue  shelf.json

Warnings
⚠ Emma has no author, so it was added without one.
  books.csv:4

Books
  added      The Hobbit
  added      Dune
  added      Emma
  unchanged  Middlemarch

Added 3 books, left 1 unchanged.

i Hint: Run shelf list to see your catalogue.
```

JSON for a successful import of one book with a warning:

```json
{"ok":true,"data":{"books":[{"title":"Emma","status":"added"}],"warnings":[{"code":"AUTHOR_MISSING","message":"Emma has no author, so it was added without one.","file":"books.csv","line":4}]}}
```

JSON when the input file is missing, with exit code 66:

```json
{"ok":false,"error":{"code":"INPUT_UNREADABLE","message":"books.csv does not exist."}}
```

Use only the exit codes the tool needs from this table, and the same ones with `--json`, so scripts can tell how a run ended.

| Exit code | Meaning                                                                   |
| --------- | ------------------------------------------------------------------------- |
| 0         | Success, including help, a completed dry run and Cancel                   |
| 1         | Unexpected failure                                                        |
| 64        | Unknown command or option, missing input, or a value that is not accepted |
| 65        | The input data can't be used                                              |
| 66        | The input couldn't be read                                                |
| 73        | An existing file or unusable path stops the write                         |
| 74        | A file couldn't be written                                                |
| 78        | The project isn't set up                                                  |
| 130       | Stopped with Ctrl+C                                                       |

## `@lewishowles/cli-style`

Use `@lewishowles/cli-style` for terminal output unless constrained. Don't hand-roll ANSI codes, tables, panels, colour, or terminal detection.

```js
import { createCliStyle } from "@lewishowles/cli-style";
const ui = createCliStyle({ argv, env, stdout });
```

## Agent use follows human use

Don't create separate agent-only CLI unless normal CLI can't expose the action. Prefer constrained commands over prompts, `--help`/`list` over searching, `--dry-run`/`doctor` over trial-and-error, structured output via `--json` not input. Test whether normal CLI can be clearer for humans before adding agent mode.
