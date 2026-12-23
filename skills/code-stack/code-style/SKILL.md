---
name: code-style
description: >
  Use this skill on every code change — even small snippets. Covers language-aware formatting, naming, documentation, organisation, reuse, and when to add a package. This is the baseline style guide for all code.
---

# Code style

**Baseline for all code, all projects, all languages.** Language skills (`/vue`, `/swift`, `/typescript`) extend this.

## Formatting

- Follow the project formatter and language syntax. Do not carry indentation, quote, semicolon, or comma rules between languages.
- JavaScript, TypeScript, and Vue: tabs; double quotes; semicolons; multi-line trailing commas; consistent property quotes.
- No trailing spaces or mixed indentation
- No one-line `if` statements — full block with braces, body on new line
- Blank lines separate distinct logical steps inside functions and loops. Treat initialisation, guards, parsing, validation, transformation, and return/output as separate steps when each has its own purpose.
- Add a blank line after a completed control-flow block before the next logical step. Keep connected clauses (`if`/`elif`/`else`, `try`/`except`/`finally`) together.
- Keep tightly coupled statements together. Don't add blank lines mechanically between every statement.
- Multi-line variable declarations should have a blank line before and after them
- Treat `await` statements like declarations: put each on its own line, or group consecutive ones together, with a blank line separating them from the assertions or other steps around them
- A statement that the formatter wraps over several lines, such as a multi-line `expect`, gets a blank line before and after it
- Repetition is a prompt to review the design (see the split signals under Organisation & abstraction), not a reason to abstract automatically. Extract only a coherent behaviour that reduces risk and clarifies callers.
- Prefer line parsing, structured APIs, or small helpers over complex regex. Use regex only when clearest; name complex patterns and explain match.
- For multi-line generated strings, prefer named values and `["line one", value, "line three"].join("\n")` over dense escaped templates.
- Split dense template expressions into named intermediate values before interpolation.

For example, separate a Python loop's guard, parsing, validation, and collection steps:

```python
records = []

for line in contents.splitlines():
	if not line or len(line) > MAX_RECORD_BYTES:
		malformed_count += int(bool(line))
		continue

	try:
		record = json.loads(line)
	except (TypeError, ValueError):
		malformed_count += 1
		continue

	if not isinstance(record, dict):
		malformed_count += 1
		continue

	records.append(record)
```

Prefer structurally correct, formatter-friendly code over hand-polished indentation. Preserve indentation where it affects syntax or meaning, but do not spend effort aligning, beautifying, or manually wrapping whitespace that the project formatter will rewrite.

## CSS

Every authored physical-direction style must either have a documented visual reason to remain physical or use its logical equivalent. Coupled overflow state and CSS require RTL browser verification before changing.

## Naming & imports

- Never abbreviate event parameter names — `event` not `e`
- Spell names in British English — `normaliseValue`, `isCancelled`, `colourScheme` — and keep the spelling an external API, dependency or language construct uses (`color`, `initialize()`). When new code sits beside one of our own existing American-spelt names, spell the new name the British way and leave the existing one until a task renames it
- Prefer "user" over "consumer"
- Destructured keys and imports: alphabetical
- Name variables after what they represent, not how they look — `alertPrefix` not `capitalisedType`
- Name each parameter, option and flag after what it changes in the result, not the situation in which a caller passes it — `includeDefaults` not `isCreate`. Its documentation says the same: what passing it does, not when a caller would pass it.
- A name that reads clearly in one file can be ambiguous in another. Check every new name against the other names already in its scope: when a bare `model`, `value`, `data`, or `item` sits beside several value-like names, give it the specific one (`selectedCountry`, not `model`). Matching a library-wide or sibling convention does not override local clarity.
- Fixed string sets: define a named constants object — `const alertTypes = { ERROR: "error", MUTED: "muted" }` — and reference it in switch/if/template expressions

## Reuse existing helpers

Before primitive operations (length, clamping, type checks, string/array/object guards, deep copy/merge): search project helper library. Don't reimplement with raw `Array.isArray`, `Math.min`, `typeof x === "string"`, etc. when helpers exist. Existing helpers carry edge-case hardening and are single source of truth.

Before writing new logic for a problem a sibling module already solves (prop detection, dedup, debounce, ref normalisation, etc.), read that sibling's implementation and reuse or match its approach. An independently reinvented mechanism is a second source of truth to keep in sync and a likely regression.

When the request or proposal names an existing page or component as the model, start from its markup and swap in the new data. Say which parts you left out and why.

## Input validation and errors

- Critical parameters: validate with the helper library (`isNonEmptyString`, `isNonEmptyArray`, `validateOrFallback`) and return early when invalid. Non-critical parameters: default in the signature, no explicit check.
- API responses: check the structure (object, array) only. Do not validate deep shape; use `get` to reach nested properties safely and decide by context when one is missing.
- Fall back gracefully where possible, such as a "No items" state, and always when the user cannot resolve the failure.
- Do not handle structurally impossible failures, or cases where the whole flow must change; let those crash loudly.
- No verbose logging by default.

## Dependencies

- Never install a package without discussion and permission. Add one only for complex work that needs real skill: frameworks, authentication, specialised libraries.
- Do not add single-function packages or JS helper libraries (`@lewishowles/helpers` replaces them) or UI component libraries (`@lewishowles/components` replaces them). Discuss adding the missing piece there instead.
- The default Vue stack packages may be recommended without a full proposal, but still ask before installing. Once installed, they come before bespoke equivalents: `vue`, `vue-router`, `pinia`, `@pinia/colada`, `vite`, `vitest`, `@vitejs/plugin-vue`, and `@vueuse/*` for storage, media queries, focus, clipboard, observers, timers, throttling, debouncing, and event listeners.
- A proposal states the problem, the existing option (helper, component, or local code), the roll-our-own complexity, why the package earns its maintenance cost, and the risk (size, maintenance, security, API churn). Confirm the package exists and is maintained with `npm view <name>` first.
- When reading a package's docs, try `<docs-url>/llms.txt` first.

## Query selectors & predicates

- **Simplicity over repetition**: group similar elements with `:is()` and use single negations
  - ✗ Verbose: `:is(button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), a[href], [tabindex]:not([tabindex='-1']))`
  - ✓ Simple: `:is(button, input, select, textarea):not([disabled]), a[href], [tabindex]:not([tabindex='-1'])`
- **Readability**: for complex selectors, use named constant with JSDoc purpose

## Organisation & abstraction

- Write each file as though it will grow, including a new file that starts small. Give each function, class, and module one job from the first version, and name each new module's job before splitting a file. In any function or visitor, split grouping, selection, transformation, and reporting into named steps rather than one dense block.
- Keep code that talks to outside tools, such as Git, a database, the file system, or a network service, separate from code that makes decisions and code that builds output. Parse each tool's output once in one place.
- Give each function one kind of result. Report failures through the language's error mechanism and represent distinct successful outcomes with a named result type. Avoid loose dictionaries or mixed results such as an integer on success and an error string on failure.
- Split signals: a function over about 40 lines, more than about three levels of nested branching, a file over about 400 lines, or the same line appearing three or more times. These are prompts to check responsibilities and split mixed work, not hard limits; a long file with one clear job may remain together.
- Put a concept in the module that owns it, not the lowest module that happens to hold the data. A lower-level module may expose its own facts or capabilities; it must not gain a caller's feature vocabulary, policy, or output shape.
- Avoid boolean parameters that switch the algorithm entirely; split into named functions instead of one function with divergent branches
- Avoid shared "switchboard" helpers that accumulate one option per caller; let each caller own its formatting/behaviour, or name distinct modes explicitly
- Prefer explicit, obviously-correct control flow over clever tricks (sentinel loops, index arithmetic) even when the clever version is correct
- For repeated structural logic, compare explicit code, existing code, a helper, and a shared abstraction. Add one only when the behaviour and callers become clearer.
- Order JavaScript modules like a Vue `script` block, including plain `.js` files and config files: variables first, then the main functions, then the helpers those functions call, then exports. A helper goes after the function that calls it, never before.
- Place each declaration next to what it composes and its callers. Setup calls (`watch`, `onClickOutside`, `useEventListener`, lifecycle hooks) group with the other setup calls near the top, not after the method block. Reading order should follow the data flow.

## Comments & documentation

- Every variable, constant, property, function, method, constructor, class, structure, enumeration, protocol, interface, and language-equivalent declaration is documented. Use a short purpose comment for values and properties, document parameters in the callable's documentation, and use JSDoc, a docstring, or the language's equivalent for callables and types.
- Clear naming does not remove the documentation requirement. The prose must still add the declaration's role, purpose, caller contract, external constraint, or surprising behaviour instead of restating its name, signature, types, or mechanics.
- Documentation explains the declaration's role, purpose, caller contract, external constraint, or surprising behaviour. Never merely restate its name, signature, types, or mechanics.
- In JavaScript and TypeScript, write the purpose comment on a variable, constant, type field or property as a one-line `//` comment. Document every function, method and class with a multi-line `/** … */` JSDoc block, even when its description fits on one line. Existing one-line `/** … */` comments are not a pattern to copy.
- In JSDoc, use `@param  {type}  name` and indent the description on the next line. Every `@param` needs that description; a bare `@param {type} name` with nothing on the next line is incomplete, even when the name looks self-evident.
- Use simple TypeScript JSDoc types (e.g. `object[]` not `Array<object>`)
- Add short purpose comment when intentional behaviour may look like bug/workaround
- No banner/divider comments; use JSDoc and blank lines
- Comments and docstrings explain current purpose, not mechanics, except for the step comments that complex code needs (below). State current behaviour and limits a caller relies on; leave out fix history and removed or former behaviour.
- Check each docstring's claim against the function body it describes. Restating the name, or asserting behaviour the code doesn't have, both fail the same as no docstring
- If a docstring needs a long list of edge cases to explain one function, check whether the function owns too many jobs and split the work instead of extending the docstring.
- For fixes, state the rule the code follows, not the avoided mechanism. Use "why" only as a guardrail (e.g. declared after `initialise()` so seeding does not emit)
- Comments inside simple code: purpose and external constraints only. Do not narrate it line by line
- In code that is hard to follow at a glance, such as a hand-written parser, put a comment above each branch or block. Say what it looks for and what it does when it finds it. Explain any step that looks odd, such as two waits in a row

  ```js
  // A backslash means the next character is part of the text, so add that
  // character and skip past both.
  if (character === "\\") {
  	text += source[position + 1];
  	position += 2;
  	continue;
  }

  // A closing quote ends the text, so return what we have collected.
  if (character === quote) {
  	return text;
  }
  ```

- Write every CSS comment as a block, even a one-line one: `/**` on its own line, `*` before each line of text, and ` */` on its own line. Never start the text on the opening line or close on the last text line.
- Document caller contract: return value, mutation, observable edge cases. Omit internal mechanics
- Lead with one line, present tense, no boilerplate. Put options in `@note`; keep `@example` short. Match surrounding tone
- Plain-language voice; no unexplained jargon or "etc". Purpose over cleverness
- Avoid inflated phrasing like "positioning context" or "caller-provided X"; don't invent a term for a concept the codebase doesn't already name (e.g. "wide panel"): reuse existing naming or ask
- A comment records a fact for the next maintainer; it does not narrate to an audience. Read each new comment and docstring aloud: if it opens by announcing the point, restates the signature or name, or ends on a flourish, cut it
- Before presenting, check new comments and Markdown for announcement openings, formulaic contrasts, vague significance, false agency, and punch-line endings. For the full prose checklist, see `writing`.
- Prefer the codebase's concrete verb or noun over abstract process terms such as "classification" or "invocation" when a plain description of the behaviour is available
- This also covers swapping an existing name for a more formal-sounding synonym, not just novel terms: if the code calls `useStorage`, describe it as storing/stored, not "persist"/"persistence"/"reactive". Match the API's own verb.
