# Command-line tests

Use [How much to test](planning.md#how-much-to-test) to choose the cases whose failure would matter for this tool. Follow the [coverage guidance](planning.md#coverage) and meet any coverage gate set by the project. Use invented fixtures throughout so tests cannot expose client or user data.

## Test the parts without a terminal

- Call the work (`run.js` in the [example layout](../../../development-stack/human-friendly-cli/references/building.md#do-the-work)) with plain input. Check the returned result or the error code and its facts so a change to the printer cannot hide a mistake in the work.
- Give terminal printers plain results and pass in arguments (`argv`), environment (`env`) and output streams. Check the meaningful text on each stream so a valid result sent to the wrong stream still fails the test.
- Give the question-asking function prepared answers, including cancellation where it matters, so the test catches a skipped question or a mishandled answer without needing a terminal.

## Run the real command

Start the command through its usual entry point in a separate process to catch broken argument handling, imports and exit codes. For a tool that people install, also run one check through its installed command name, because running the source file cannot show that the installed command is missing or will not start. Give each run a short time limit and closed or empty standard input so a command waiting for an answer fails the test instead of hanging it.

When [How much to test](planning.md#how-much-to-test) calls for full testing, cover every row below that applies to the tool. Otherwise, pick the rows that matter. Run each selected case with and without `--json` so both people and scripts get the expected result.

Assert standard output, standard error and the exit code together so a correct message on the wrong stream or a misleading exit code fails the check. In JSON mode, check that standard output has exactly one line and parse the whole stream as JSON so stray text and extra lines fail the test. Check meaningful content and structured values so a change in colour or spacing cannot break the test.

| Case                                      | What to check                                                                                                                                              |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Normal run                                | Check the expected result and warnings under [Output](../../../development-stack/human-friendly-cli/SKILL.md#output).                                      |
| Bare command                              | Use [Discovery](../../../development-stack/human-friendly-cli/SKILL.md#discovery) to decide what is expected. A one-job tool may do its job when run bare. |
| Unknown command                           | Check the rejected name and the correction under [Mistakes](../../../development-stack/human-friendly-cli/SKILL.md#mistakes).                              |
| Unknown option                            | Give a valid command a mistyped option and check its error under [Mistakes](../../../development-stack/human-friendly-cli/SKILL.md#mistakes).              |
| Missing required input without a terminal | Choose an input with no default and check how to supply it under [Questions](../../../development-stack/human-friendly-cli/SKILL.md#questions).            |
| Tool fails to start                       | Check the unexpected failure under [Output](../../../development-stack/human-friendly-cli/SKILL.md#output).                                                |

To trigger a startup failure, copy a small, runnable fixture of the tool into a temporary folder. In that copy, replace the module that `cli.js` loads for the chosen command (`index.js`, or `run.js` in a small tool) with one that throws a distinctive error when loaded. The real entry point can still start and catch the failure at its dynamic [command import](../../../development-stack/human-friendly-cli/references/building.md#show-the-outcome-and-finish). Check for the fixture's error on standard error so a missing dependency cannot make the test pass by accident.

## Check what was written

Run file-changing cases in a fresh temporary folder so the command works on test files. Read the directory and its files after each run so a correct report cannot hide a bad write. Use [Writing files](../../../development-stack/human-friendly-cli/SKILL.md#writing-files) for the expected results.

- Read back a successful write to catch missing or incorrect content.
- Compare the directory and its contents before and after `--dry-run` to catch any write.
- Put an otherwise writable path before a conflicting path in the plan. After the command refuses the conflict, check that every file matches the original contents and no extra file appeared, so a partial write fails the test.
- Run a conflicting plan with `--skip-existing` and check that the differing file is untouched. Run it again with `--overwrite` and check that only the planned files were replaced. These catch an option that is accepted but never reaches the work.
- For a change that is hard to undo, run without `--yes` and check that the command exits 64 and changes nothing, so a missing confirmation cannot lose files.
- Repeat a successful run and check that identical files were left alone. Compare their contents and modification times to catch a rewrite of the same bytes.
- Remove the temporary folder in test cleanup, even when an assertion fails, so leftover files cannot affect later runs.

## Example using Vitest

This checks the invented `shelf` tool from its project root. An empty temporary working directory makes `books.csv` reliably absent so the check exercises the real command's error path.

```js
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { expect, test } from "vitest";

test("Reports a missing book list as JSON", () => {
	const cwd = mkdtempSync(join(tmpdir(), "shelf-test-"));

	try {
		const result = spawnSync(process.execPath, [resolve("src/cli.js"), "import", "books.csv", "--json"], {
			cwd,
			encoding: "utf8",
			killSignal: "SIGKILL",
			stdio: ["ignore", "pipe", "pipe"],
			timeout: 2_000,
		});

		expect(result.error).toBeUndefined();
		expect(result.status).toBe(66);
		expect(result.stderr).toBe("");
		expect(result.stdout.replace(/\r?\n$/, "")).not.toMatch(/[\r\n]/);
		expect(JSON.parse(result.stdout)).toMatchObject({
			ok: false,
			error: { code: "INPUT_UNREADABLE", message: expect.stringContaining("books.csv") },
		});
	} finally {
		rmSync(cwd, { force: true, recursive: true });
	}
});
```
