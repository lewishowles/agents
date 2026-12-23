# Testing strategy

## How much to test

Before proposing or writing tests, work out what would go wrong, and for whom, if the code broke. Use the first row that fits. The rest of this guide covers how to test well within that amount.

| Project                                                       | How much to test                                                                               |
| ------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| Starter template whose files the project owner will change    | Only what the task asks for                                                                    |
| Throwaway script, or a tool the human is not using yet        | One quick check that the main path works                                                       |
| Personal tool the human uses for real work                    | One quick check of the main path, plus tests for anything that could lose or damage saved data |
| Live app, published library, or anything other people rely on | Full testing of the behaviour the change affects, as described below                           |

Read the `Human using the tool:` line in the project's root `AGENTS.md` to see whether a tool is in use. If nothing shows which row fits, ask the human.

For full testing:

- Cover every way a user can trigger the behaviour. A field that saves when it loses focus needs a check for a mouse click elsewhere as well as the Tab key.
- Use the values the real app supplies. If a form sends numbers as strings, test with strings.
- When replacing tests, keep covering the behaviour the old ones checked, unless that behaviour has gone.

For every project:

- Keep the size of a test in proportion to the failure it guards against. Leave out a test that costs more to write and maintain than that failure would cost to notice and fix.
- If a test is slow or awkward, ask whether it is worth keeping before working around the problem.
- Add no tests when the human asks for a simple change without them.
- Invent the names and values in fixtures and examples. Never copy them from a client's export, schema or real data.
- Ask the human before creating a new browser test file, and say what it would catch. Existing browser tests can be updated without asking.

## The test pyramid

```
        /‾‾‾‾‾‾‾‾‾‾‾\
       /   e2e / full  \   Few. Cover critical user journeys only.
      /‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\
     /  component / browser \  Some. What the user sees and interacts with.
    /‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\
   /    unit / composable     \  Many. Logic, computed values, edge cases.
  /‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\
```

More tests at bottom: fast, isolated, cheap. Fewer at top: slow, realistic, expensive.

Use `agent-run list --json` to choose verification. Prefer `agent-run run <name> --json` for the narrowest registered check; during verification, preview and register a missing command with `agent-run detect --json` and `agent-run detect --add <name>` (or `--all`), then report what you registered. Do not register commands during planning or review. Keep manual-only commands with the human.

## What to test at each layer

| Layer     | Test with            | Test what                                                            |
| --------- | -------------------- | -------------------------------------------------------------------- |
| Unit      | Vitest               | Composables, computed properties, helpers, edge cases, invalid input |
| Component | Playwright / Cypress | Rendered output, ARIA attributes, user interactions, slot behaviour  |
| E2E       | Playwright           | Full user journeys: register → login → complete a task               |

**Don't duplicate coverage across layers.** If a composable is unit-tested, component test only proves wiring.

## Strategy by system type

Use this when deciding where coverage belongs:

| System type    | Useful coverage                                                                                                         |
| -------------- | ----------------------------------------------------------------------------------------------------------------------- |
| API endpoints  | Unit-test business rules; integration-test HTTP contracts, auth failures, validation, and error responses               |
| Data pipelines | Validate inputs, transformations, idempotency, retry behaviour, and corrupt or partial data                             |
| Frontend       | Cover composables, component interactions, accessibility states, and critical user journeys                             |
| Infrastructure | Prefer smoke tests, config validation, rollback rehearsal, and monitoring checks over brittle implementation assertions |

## What to skip

- Methods delegating entirely to `@lewishowles/helpers` — tested there.
- Implementation details: internal refs, private methods, hidden structure.
- Framework behaviour: Vue reactivity, Vitest machinery.
- Rendered DOM structure for its own sake — test what it communicates, not tag choice.
- Visual styling, such as colours, corner radius, and size. The human checks it by eye.
- Fixes that only change file contents, such as adding a font to a build or a rule to a stylesheet. Do not add a test, even if a browser could show the rendered result.

## TDD workflow

Use for new behaviour, especially composables and helpers.

1. **Red** — write smallest failing test for desired behaviour. Run it; confirm meaningful failure, not syntax error.
2. **Green** — write the minimum code to make it pass. Don't over-engineer.
3. **Refactor** — clean up the implementation while keeping tests green.

**Why watch it fail first:** a test that passes immediately proves nothing. Failure proves it exercises intended path.

### TDD in practice for Vue

- Start with composables — pure functions, easy to test in isolation
- Move to component logic once composable behaviour is verified
- Add component tests last for the rendered/interactive layer

## When to write tests after the fact

After fixing a bug, add a regression test only when the fix changes behaviour a user or caller relies on, such as output, a return value, a rendered or interactive result, or an error. Write the test before the fix and confirm it fails because of the bug.

A fix that only changes file contents gets no test, even if a browser test of the rendered result is possible (see [What to skip](#what-to-skip)).

When refactoring, add tests for touched paths where they cover behaviour. Prioritise code that has broken before or changes frequently.

## Where to put a new test

Copy the layout of the project's existing tests: their folders, file names, and grouping. If that layout differs from this skill's conventions, follow the project and tell the human what differs. Use the conventions in [unit tests](unit.md) and [examples](examples.md) only when the project has no tests to copy.

## Coverage

Coverage measures execution, not verification. 100% with weak assertions is worse than 70% with sharp ones. Where [How much to test](#how-much-to-test) calls for full testing, cover:

- All happy paths.
- Key unhappy paths: invalid input, network failure, empty state.
- Boundary conditions: 0, 1, many; empty string; null/undefined.
