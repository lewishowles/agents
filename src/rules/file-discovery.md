## File discovery

Minimise token cost while discovering files; answer the narrow question with the smallest output.

- Prefer `rg` and `rg --files` for targeted searches in the smallest relevant directory. A straightforward targeted search needs no skill. Load `code-lookup` for broader searches, searches of ignored files, or a search that a guard hook blocks.
- Do not inspect generated, vendored, cached, build, dependency, or large binary content (`node_modules`, `dist`, `build`, `.git`, coverage, screenshots, generated bundles) unless asked or a reported failure points to a specific path. Read local secrets only when explicitly asked.
- If a task packet, handoff, or the user's message already names the exact target file(s), symbol, or finding, skip indexing and search entirely and read the named location directly. Only search when the target is genuinely unknown or the handoff is incomplete.
- After making file edits, do not self-review with `git diff` or by reading several changed files in sequence; use `git status --short` to list touched files, and diagnostics, formatter output, a symbol lookup, or one targeted read when needed.
- For build artefact checks, inspect the exact expected output path rather than listing whole build trees.
- If a command unexpectedly starts dumping large output, stop using that pattern and switch to a narrower command.
- If a user says a file exists and a search cannot find it, re-run with `--no-ignore` before concluding it is missing, then say whether gitignored files were included.
- Never rely on a remembered line number to offset-read into a file. Formatters shift lines on save. Find the current line with `rg -n -C 3 'pattern' file`; the lines around each match are often all you need. If you need more, read only that span: the Read tool with an offset and limit, or `sed -n '120,160p' file` in a shell.
- Never use a `&&` chain to conclude a file exists or is absent. A `&&` exits non-zero silently on any failure in the chain, not just a missing file. Use the Read tool or an explicit `[[ -f path ]]` check with a verified exit status instead.
