# A full guide rewrite: Domain mapper Vue admin pages

This example shows an editorial rewrite of a guide for a developer who knows Vue and Xano but has not used Domain mapper. The reader needs to generate admin pages, understand which pages appear, finish the work the generator cannot do, and preview the result. Both versions appear in full, exactly as they were just before and just after the rewrite. A section on reference dropdowns, added to the guide later, is left out.

## Original guide

````markdown
# Vue admin output

The `vue-admin` target writes files for one table.

## What your Vue project needs

The generated files expect a Vue 3 project with `@/` pointing to its `src/` folder and Vue Router file-based routing that supports `definePage` from `vue-router/experimental`. Put the generated files under that project's `src/` folder so the pages are picked up.

The project also needs:

- `@/composables/api`, exporting a default `useApi()` function. It must return an object with a lowercase method for each HTTP method the generated endpoints use (`get`, `post`, `patch` or `put`). Reads call `api.get(path)`; creates and updates call `api.<method>(path, body)`.
- `@/queries/use-list-query/use-list-query`, `@/queries/use-query-wrapper/use-query-wrapper` and `@/queries/use-mutation-wrapper/use-mutation-wrapper`
- `vue`, `vue-router`, `@vueuse/core`, `@lewishowles/helpers` and `@lewishowles/components/composables`, which provides `useFlashMessages`
- These components registered globally: `page-title`, `router-link-tag`, `loading-indicator`, `content-card`, `content-card-section`, `content-card-footer`, `data-table`, `relative-date`, `ui-button`, `none-found`, `form-wrapper`, `form-fieldset` and `form-field`

The pages depend on the endpoints found in the export:

| Endpoints                  | Page written                      |
| -------------------------- | --------------------------------- |
| List with supported paging | List page; required for every run |
| Create                     | Create page                       |
| Read and update            | Edit page                         |

If a create, read or update endpoint is missing, the page that needs it is skipped and the command reports a warning. Add the endpoint to the export and run generate again. The [Xano export guide](xano-limits.md) explains the required list endpoint.

## Files written

Paths below are relative to the output folder (`src` by default). `<plural>` and `<singular>` come from the name options; `<id>` is the chosen record ID field.

| Path                                                      | Purpose                     | When written                   |
| --------------------------------------------------------- | --------------------------- | ------------------------------ |
| `queries/<plural>/definition.js`                          | API routes and settings     | Every run                      |
| `queries/<plural>/keys.js`                                | Query keys                  | Every run                      |
| `queries/<plural>/helpers.js`                             | Record format conversion    | Every run                      |
| `queries/<plural>/mock.js`                                | Sample rows for mock mode   | Every run                      |
| `queries/<plural>/list.js`                                | List request                | Every run                      |
| `queries/<plural>/details.js`                             | Single-record request       | Every run                      |
| `queries/<plural>/actions.js`                             | Create and update requests  | Every run                      |
| `helpers/api/insert-path-id.js`                           | Shared record ID helper     | Every run                      |
| `helpers/api/is-record-id.js`                             | Shared record ID check      | Every run                      |
| `queries/use-record-query/use-record-query.js`            | Shared record request       | Every run                      |
| `queries/use-record-mutation/use-record-mutation.js`      | Shared save request         | Every run                      |
| `composables/<plural>/index.js`                           | List state                  | Every run                      |
| `pages/(app)/<plural>/(list).vue`                         | List page                   | Every run                      |
| `components/<plural>/<singular>-form/<singular>-form.vue` | Shared create and edit form | Every run                      |
| `pages/(app)/<plural>/create.vue`                         | Create page                 | With a create endpoint         |
| `pages/(app)/<plural>/[<id>].vue`                         | Edit page                   | With read and update endpoints |
| `helpers/forms/build-update-payload.js`                   | Shared update helper        | With an edit page              |
| `composables/forms/use-record-save.js`                    | Shared save state           | With a create or edit page     |

Generating another table reuses the five shared files (the record ID helper, the record request, the save request, and the update and save helpers) when their contents still match. Every table's `details.js` loads its record through the shared record request, and its `actions.js` sends creates and updates through the shared save request.

A record route with more than one path placeholder has only its first placeholder filled with the record ID; the rest are left as written.

## Form controls

The form uses each page's endpoint inputs. These model types get controls:

| Input type                 | Control                                      |
| -------------------------- | -------------------------------------------- |
| Text, email, password      | Matching text, email or password input       |
| Integer, decimal           | Number input                                 |
| Boolean                    | Checkbox                                     |
| Date, timestamp            | Date input or local date and time input      |
| Enum                       | Select with the endpoint's choices           |
| Reference to another table | Number input to replace with a record picker |

The chosen record ID input (`id` by default) and timestamps whose default is the current time are left off the form.

JSON, object, UUID, list and unknown inputs are marked for manual work in the generated form. A warning names any required input that the form cannot fill; add its control before using that page to save records.

## Try mock mode

Set `VITE_MOCK_DATA=true` in the generated Vue project's environment. The list shows five made-up rows, numbered 1 to 5, with a row total of 5. Text values read `Sample <label> 1` through `Sample <label> 5`; numbers and references to other tables use the row number, checkboxes alternate off and on, dropdowns cycle through their options, and dates are a day apart. The rows are the same on every run. List columns with an unknown or array type stay blank in sample rows.

You can open any of the five rows on its edit page. An ID outside those rows shows the usual not-found page. Creating or editing in sample mode shows the normal success message, but stores nothing. The browser console logs `Sample mode is on, so nothing was saved.` alongside the request that would have been sent.

## Finish by hand

- Add controls for inputs marked in the generated form, including a picker for table references when needed
- Check that your file-based router picked up the list, create and edit pages that were written
- Connect `src/composables/api` to your backend
- Test the pages against your own Xano endpoints; they have not been checked against a live server

Delete and a read-only record page are not generated. See [JSON output and exit codes](json-and-exit-codes.md) for warning codes.
````

## Approved guide

````markdown
# Set up Vue admin pages

Domain mapper generates Vue admin pages from a Xano export.

## Requirements

Start with a Vue project based on the Vue boilerplate. It supplies the file-based router, API helpers and component library that the generated pages use.

Your Xano export needs a [list endpoint with supported paging](xano-limits.md#list-endpoint-required-for-generation). Generation stops if the table does not have one.

## Generate pages

With your Xano export in a xano folder beside your Vue project, run the following from your project's root to generate pages for the book table:

```sh
domain-mapper generate book --source ../xano
```

Replace book with your table name, or omit it to choose a table interactively.

For other options and how existing files are handled, see the [generate guide](generate.md).

## Using the generated pages

The pages generated depend on the endpoints available in your Xano export:

- **List:** always generated
- **Create:** requires a create endpoint
- **Edit:** requires both read and update endpoints

Pages without the necessary endpoints are skipped with a warning. Delete and read-only detail pages are not generated.

The pages and their supporting files are generated under `src/` by default.

The command warns you when a generated form cannot fill a required input. Add controls for these inputs and record pickers for references to other tables where needed.

Test the generated pages against your Xano endpoints before using them with live data.

## Previewing without a backend

To try the pages with sample records, add this line to your Vue project's `.env` file, then restart the development server:

```text
VITE_MOCK_DATA=true
```

The pages use sample records instead of API requests, and nothing is saved. Remove the line and restart the server to turn sample mode off.
````

## What changed and why

### Removed

- The inventory of generated query, helper, composable and form-component files, including each path and purpose, is gone. Someone setting up pages needs to know where to find the output and which pages exist, not every supporting file the generator writes.
- The explanation of shared-file reuse and how `details.js` and `actions.js` call the shared requests is gone. It describes implementation that does not help the reader generate or use a page.
- The table mapping text, number, Boolean, date, enum and reference inputs to controls is gone, along with the rules for omitting the record ID and defaulted timestamps. The actionable form limitation remains; the exact mapping is not needed to start using the pages.
- The list of JSON, object, UUID, list and unknown inputs is gone. The warning and the action it requires remain, so the reader can respond to the form that was actually generated.
- The mock-data details about five rows, sample labels, column values, repeatability, blank columns, edit and not-found behaviour, the success message and console log are gone. These details explain how sample data is made, but nobody needs them to turn on a preview.
- The separate router check is gone. The approved guide requires the Vue boilerplate, which supplies file-based routing, and tells the reader to test the generated pages against their Xano endpoints.
- The instruction to connect `src/composables/api` to the backend is gone. The approved guide instead says that the Vue boilerplate supplies API helpers and asks the reader to test the pages against their Xano endpoints before using live data.
- The instruction to add a missing endpoint and regenerate is gone. The warning still tells the reader why a page was skipped; the generate guide owns what happens when files already exist.
- The link to warning codes is gone. Readers looking up a warning code go to the JSON and exit-code reference, not a setup guide.

### Combined

- The detailed routing, API helper, query helper, package and component prerequisites become one requirement to start from the Vue boilerplate. The approved guide names the file-based router, API helpers and component library it supplies without claiming that it covers each path in the original list.
- The endpoint table becomes three short page conditions beside the generated result. The missing-endpoint warning stays with those conditions, so the reader can understand a skipped page immediately.
- The required-input warning and the manual-work checklist become one instruction beside the generated pages: add controls and record pickers where needed. The live-endpoint test also moves into this section, at the point before the pages would be used with real data.
- The mock-mode paragraphs become a short optional preview workflow. The setting, sample-record result and no-save limitation remain; the extra record-by-record description is removed.

### Kept

- A list endpoint with supported paging remains a requirement near the start of the guide. The revised guide gives it its own sentence, adds that generation stops without one, and keeps the link to the Xano export requirements.
- The list page is always generated, while create needs a create endpoint and edit needs both read and update endpoints. Pages that lack endpoints are skipped with a warning.
- The output defaults to `src/`, and delete and read-only record pages are not generated. The original told readers to put the files under `src/` so the router would pick them up; the revised guide says the command writes them there by default.
- A required input the generator cannot fill needs a control added before saving; table references may need a record picker. The live-endpoint test remains, while the original's explanation that the pages had not been checked against a live server is shortened to the action: test against your Xano endpoints before using live data.
- `VITE_MOCK_DATA=true` still enables sample records without saving. The revised guide makes the `.env` location and restart steps explicit, including how to turn sample mode off.

### Moved

- Page conditions, warnings, the output folder and remaining form work move from separate reference and checklist sections into Using the generated pages, where the reader checks what the command produced.
- Sample mode moves after the main generation and use path, under Previewing without a backend, because it is optional.
- The three page-file paths, their endpoint conditions and the note about filling only the first record-route placeholder move to Generated files in the generate guide. That section puts the paths beside the name and ID options that fill them; the Vue admin guide keeps the page conditions without the file inventory.
- The Vue admin guide points to the generate guide for options and existing-file handling; the moved page paths and placeholder note are in the same guide. The Xano export link stays beside the requirement it explains, so each reference is reached from the step it supports.

### Added

- The new title, Set up Vue admin pages, and opening sentence name the reader's task and say that Domain mapper generates those pages from a Xano export. The original title named an output target instead of the setup task.
- Generate pages gives the reader a command, `domain-mapper generate book --source ../xano`, and explains the `book` table, the export's location beside the Vue project, and the project-root working directory before the command. It also says the table can be changed or chosen interactively, so the reader can run the example for their own export.
