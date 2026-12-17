# Writing — plain English corpus

Real corrections from this repository, kept as before-and-after pairs.

Use this instead of extending a banned-word list. Every wording correction logged here used a phrase that no list contained, so banning each phrase after the fact never prevents the next one. Reading a few pairs teaches the shape of the mistake, which does transfer.

When a wording correction is logged during friction review, add the pair here. Only promote a word to the avoid-list in the skill body if the same word recurs across separate incidents.

## The shapes these mistakes take

Most entries below are one of five patterns. Recognising the pattern matters more than memorising the phrase:

- **Abstract noun for a concrete act** — "persistence" where the code says store
- **Umbrella compression** — one grand noun phrase standing in for the specific records or actions involved
- **Mechanism instead of outcome** — how the machinery works, where the reader wants what changes
- **Invented term** — a new name for something the codebase, or a sibling component, already names
- **What it is, not what to do with it** — a definition where the reader needs an instruction or an example

## Commit messages

**Before:** `retain exit codes for explicit tool errors`
**After:** `show exit codes when a tool fails`
**Why:** the first describes internal handling. The reader wants the visible change.

**Before:** `preserve bounded rollout evidence and provenance`
**After:** name the records involved, such as session links, completion events, and rollbacks
**Why:** "evidence and provenance" is an umbrella that hides which records the commit actually touched.

**Before:** `react to an injected heading level change`
**After:** `update when the heading level changes at runtime`
**Why:** "react to an injected X" is framework mechanics. The behaviour is that it updates.

**Before:** `feat(cli): reflect project presence in the interactive root menu`
**After:** `feat(cli): show whether a project is set up in the main menu`
**Why:** "reflect project presence" makes the reader work out what appears on screen.

**Before:** a body that walks through the planner handoff, the confirmation, opening the editor and checking its exit status
**After:** "You can now edit the plan in your own editor before it runs."
**Why:** the diff already shows the steps. The body says what someone can now do.

## Questions to the user

**Before:** "Should the minimum Node version go up to 24.2?"
**After:** "On Node 24.0 and 24.1, running the command does nothing and shows no error. Should we require Node 24.2 or later, so people are told to upgrade instead? I'd require it, because a command that does nothing is hard to diagnose."
**Why:** the first leaves out what goes wrong, so the reader cannot answer without looking it up.

**Before:** "Should we support the old-layout database?"
**After:** "If someone last opened the app before March, their saved timers are in an older file format. Should the app convert them, or start with an empty list? I'd convert them, so nobody loses their timers."
**Why:** "old-layout database" is our own shorthand. The second says who is affected and what each answer does.

**Before:** "How should I comment out this function's JSDoc?"
**After:** no question; leave the JSDoc as it is and carry on
**Why:** only one answer made sense, so asking wasted the user's time.

## Comments inside functions

**Before:** `// Loop through the rows and add each total.`
**After:** `// Refunds are stored as negative totals, so adding every row gives the net amount.`
**Why:** the code already shows the loop. The comment explains what the reader cannot see.

**Before:** two `await nextTick()` calls in a row with no comment
**After:** `// The first wait renders the new items. The second lets the list measure them, so we scroll to the real end.`
**Why:** without the reason, the second wait looks like a mistake and may be removed.

**Before:** a `watch` with no comment
**After:** `// When the table name changes, load the columns saved for that table.`
**Why:** say what sets a watcher off and what it does in response.

**Before:** `// The request for the old page is never built.`
**After:** `// Go back to page one when the filter changes, because the new results may have fewer pages.`
**Why:** the first makes a promise the code does not enforce. The second says what the code does and why.

## CSS custom properties

**Before:** "This sets the space between the label and the field."
**After:** "The space between the label and the field."
**Why:** a short phrase naming the value is enough. Keep "The", as "Space between label and field" reads like a clipped note.

## JSDoc, props, and reference descriptions

**Before:** "Receives the selected driver instead of saving the trip, for example while preparing to start it."
**After:** "Called with the chosen driver. When this is set, the window does not save the trip itself."
**Why:** the first squeezes two facts into one sentence and leaves the reader to work out who does what.

**Before:** `@param {object} options.name - The table name, used to persist column visibility.`
**After:** `@param {string|Ref<string>|Function} options.name - The table name as a plain value, ref, or getter. It identifies where column visibility is stored.`
**Why:** the type tag claimed a shape that was not true, and the description named a mechanism rather than what the caller passes.

**Before:** "Accessible name for the scroll region, read by screen readers and other assistive technology when no caption is provided."
**After:** "A short phrase describing what the table shows, for example Recent orders or Team members, so screen reader users can identify the scrollable region when the table has no visible caption."
**Why:** the first defines the prop. The second tells the caller what to put in it, with a concrete value.

**Before:** `the active storage ref for the current table identity`
**After:** `the user's stored preference`
**Why:** an invented compound noun for something with an ordinary name.

**Before:** `JSDoc token`, `source representation`, `a documented node`
**After:** the plain names the codebase already uses for those things
**Why:** inflated terms for concepts the codebase does not name that way.

## Test names

**Before:** `should start persistence when a table name becomes available`
**After:** `should start storing density once a table name becomes available`
**Why:** "persistence" matches no real API. The API is `useStorage`, so "storing" is both plainer and more accurate.

**Before:** `Propagates an update error and invalidates`
**After:** `Shows the error and reloads the record when an update fails`
**Why:** the first names internal steps. The second says what happens and when.

**Before:** `Exercise extraction shape, ordering, matching, errors, and live status.`
**After:** name what the tests prove about the extractor
**Why:** a run of abstract nouns that would describe almost any test file.

## Documentation and summaries

**Before:** "Persist column visibility when users change the table configuration."
**After:** "Store column visibility when users change the table configuration."
**Why:** "persist" is jargon for "store", and the real API says storage.

**Before:** `affordances`, `opens at its end`
**After:** `indicators`, matching the wording the sibling component already uses
**Why:** new terminology for a behaviour a sibling component had already named. Check the sibling before inventing a term.

## Structural and editorial documentation examples

For a complete before-and-after guide rewrite with the reason for each change, see [the Domain mapper Vue admin guide example](domain-mapper-guide-example.md).

These examples follow one fictional guide: using Pageforge, a command-line tool, to generate Vue admin pages from a Tidebase export. **Before** passages marked "Original guide" come from the guide's first version; the others are rough drafts of common mistakes. **After** passages show editorial choices, not a template to copy.

**Context and one connected instruction**

**Before:** "Put your Tidebase export beside the Vue project." Then a separate "Run the command" step with `pageforge generate book --source ../tidebase`, followed by another step explaining that `book` is the table name.
**After:** With your Tidebase export in a `tidebase` folder beside your Vue project, run the following from your project's root to generate pages for the `book` table:

```sh
pageforge generate book --source ../tidebase
```

Replace `book` with your table name, or omit it to choose a table interactively.
**Why:** the reader has the table name, export location and working directory before a copyable command, while the instruction stays together.

**A useful prerequisite**

**Before:** Original guide: "`@/composables/api`, exporting a default `useApi()` function. It must return an object with a lowercase method for each HTTP method the generated endpoints use (`get`, `post`, `patch` or `put`). Reads call `api.get(path)`; creates and updates call `api.<method>(path, body)`."
**After:** Start with a Vue project based on the Harbour starter. It supplies the file-based router, API helpers and component library that the generated pages use.
**Why:** the reader can choose a project that provides what the pages need, without learning the API helper's internal contract.

**Keep setup in its own guide**

**Before:** A walkthrough of installing dependencies and starting the Harbour starter appears before the command to generate admin pages from a Tidebase export.
**After:** Start with a Vue project based on the Harbour starter. For its dependency installation and development server, see "Getting started" in the starter's README.
**Why:** readers who already have the required project can reach the generation task, while readers who need one have the right setup instructions.

**Keep an optional feature beside the main path**

**Before:** In the middle of the steps for generating Vue admin pages, the guide tells readers to set `VITE_MOCK_DATA=true` and restart the development server to try sample records.
**After:** Under "Previewing without a backend": To try the pages with sample records, add this line to your Vue project's `.env` file, then restart the development server:

```text
VITE_MOCK_DATA=true
```

The pages use sample records instead of API requests, and nothing is saved. Remove the line and restart the server to turn sample mode off.
**Why:** readers can finish generating pages before choosing the optional preview, and they can turn it off when they are ready to use the API.

**Leave unnecessary detail out**

**Before:** Original guide: "The list shows five made-up rows, numbered 1 to 5, with a row total of 5. Text values read `Sample <label> 1` through `Sample <label> 5`; numbers and references to other tables use the row number, checkboxes alternate off and on, dropdowns cycle through their options, and dates are a day apart."
**After:** "The pages use sample records instead of API requests, and nothing is saved."
**Why:** the reader learns what sample mode does and its visible limit. The value patterns do not help them use it or judge the result.

**Point to reference detail where it helps**

**Before:** A guide to generating Vue admin pages from a Tidebase export repeats every command option and existing-file rule after its first example.
**After:** "For other options and how existing files are handled, see the Pageforge guide 'Generate files', especially its 'When files already exist' section."
**Why:** readers can complete the first workflow here and find the detailed choices in the existing command guide.

**A document-level reading path**

**Before:** Original guide: `What your Vue project needs` → `Files written` → `Form controls` → `Try mock mode` → `Finish by hand`
**After:** Revised guide: `Requirements` → `Generate pages` → `Using the generated pages` → `Previewing without a backend`
**Why:** the revised guide leads from prerequisites to a first generation run and its results. The optional preview now comes last, after readers have seen the generated pages, rather than before the steps to finish by hand. Useful page and form facts stay in shorter form, the guide links to "Generate files" for options and existing-file handling, and the per-file inventory and sample-record construction details are removed.

## What stays unchanged

For a wording revision, making prose plainer must not change the source's meaning or claims. Keep every fact, name, number, file path, command, and identifier exactly as it was. If a term cannot be simplified without changing the claim, keep the precise term and explain it once. An editorial revision may also change which details stay; see [Fidelity before style](general.md#fidelity-before-style).
