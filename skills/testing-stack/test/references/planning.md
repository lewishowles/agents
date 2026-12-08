# Testing strategy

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

Coverage measures execution, not verification. 100% with weak assertions is worse than 70% with sharp ones. Cover:

- All happy paths.
- Key unhappy paths: invalid input, network failure, empty state.
- Boundary conditions: 0, 1, many; empty string; null/undefined.
