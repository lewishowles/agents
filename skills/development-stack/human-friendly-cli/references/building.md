# Building a command-line tool

Before writing any code, draft the help, one successful run and one error in plain text. Agree the drafts with the human while the wording and order are still cheap to change.

## Start small

A one-command tool can start with `cli.js`, `run.js` and one printing file. Add a file or folder when there is a job for it. When adding a second command, give each command its own folder with `arguments.js`, `run.js` and `index.js` so it owns its inputs, work and flow. Add `questions.js` only for commands that ask questions. Put `error-codes.js` and the shared terminal printers in place by then so both commands report outcomes consistently. Follow the `code-style` skill for general guidance on splitting files.

The invented `shelf` tool catalogues books. The tree shows what `shelf` can grow into as it gains more commands. The JavaScript filenames illustrate roles that apply in any language.

```text
shelf/
└── src/
    ├── cli.js
    ├── error-codes.js
    ├── commands/
    │   └── import/
    │       ├── arguments.js
    │       ├── questions.js
    │       ├── run.js
    │       └── index.js
    ├── terminal/
    │   ├── ask.js
    │   ├── show-help.js
    │   ├── show-import.js
    │   ├── show-json.js
    │   └── show-error.js
    └── files/
```

## Choose a command

- `cli.js` selects a command and passes its arguments to its `index.js`. A command can be added here without changing how the others work. For an unknown command, `cli.js` sends an error code and its facts to the terminal printer.
- Before loading the command, `cli.js` uses the tool's argument parser to recognise global options such as `--json` and leaves any options it does not recognise for the command's `arguments.js` to check. Searching `argv` for `--json` would also match literal text after the `--` separator. `cli.js` passes the output mode to `index.js`, which uses it for the whole command.
- Keep root help in `cli.js` and command help in `arguments.js`, both as plain data. Pass either to `terminal/show-help.js` for text or to `terminal/show-json.js` for JSON, so both formats use the same help content.

## Collect inputs

- `index.js` reads arguments through `arguments.js`. When `arguments.js` rejects a flag, it returns an error code and its facts, which `index.js` hands to the same terminal printers used for other errors.
- `index.js` answers `--help` before checking required input, asking questions or starting work.
- `questions.js` decides what to ask, including confirmations, and returns answers, an error code with its facts, or a cancelled outcome that says whether the person cancelled or pressed Ctrl+C. It receives a question-asking function from `terminal/ask.js`, so it can be tested with prepared answers. Follow [Questions](../SKILL.md#questions) for when to ask.
- `index.js` calls `run.js` only once it has the answers and passes plain values, so missing input or cancellation cannot start the work.

## Do the work

- `run.js` returns a structured result or an error code with the facts needed to explain it. Keep printing in the printers. `run.js` never imports a printer or anything from `terminal/`, so the work can be tested without a terminal.
- When progress should be shown, `index.js` passes `run.js` a plain progress function from the terminal layer. This keeps terminal imports out of the work. Follow [Output](../SKILL.md#output) for when to show progress.
- The command decides what should happen to files, including rules specific to that command, such as what counts as a conflict in its data. `files/` checks whether the planned operations are safe and reports what actually happened. Keep the shared whole-plan check and file statuses in `files/`. Use separate read and write helpers, and pass plain data to the plan checks so they can be tested without touching disk. Follow [Writing files](../SKILL.md#writing-files) for the shared rules.
- When commands need the same work, move it into a module named for what it does, beside `commands/`. For `shelf`, that could be `src/catalogue.js`. Both commands can use it without importing each other.

## Show the outcome and finish

- `index.js` hands the outcome to one printer and returns the exit code to `cli.js`. Use `show-import.js` for import results and cancellation, `show-error.js` for errors shown to people, or `show-json.js` for JSON. Both modes use the same outcome, so they report the same result.
- Keep one definition per error code in `error-codes.js` beside `cli.js`, with its exit code, title and hint. Each definition also builds the explanation from the error's facts, so `show-error.js` and `show-json.js` use the same message. Scripts rely on the error and exit codes, and this location lets `run.js` use them without importing from `terminal/`. Follow [Output](../SKILL.md#output) and [Mistakes](../SKILL.md#mistakes) for what to print and which exit codes to use.
- Build `ui` only in the terminal layer so the rest of the command works without a terminal. When a command keeps its printer in `show.js`, `index.js` gets `ui` from the terminal layer and passes it to `show.js`. Pass `argv`, `env`, `stdout` and `stderr` into the terminal layer explicitly so output can be reproduced in tests. Follow [Mistakes](../SKILL.md#mistakes) and [Output](../SKILL.md#output) to choose the stream for `createCliStyle`.
- In `cli.js`, load the chosen command within the code covered by the `try` and `catch`, using `import()` in JavaScript. Send unexpected failures to the same terminal printers so a failed import follows the output rules too.
- `cli.js` alone sets the process exit code and lets the process end by itself. Ending it early can cut off output or stop a test run.

Keep shared printers and `ask.js` in `terminal/`. When a command needs its own printer, it can use `terminal/show-<command>.js` as in the tree, or `show.js` in the command's folder. With several commands, keeping a printer beside its command makes it easier to change them together.
