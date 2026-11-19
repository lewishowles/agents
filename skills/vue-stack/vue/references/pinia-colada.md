# Pinia Colada

Pinia Colada manages Vue server state: caching, deduplication, background revalidation, and mutation coordination. It sits above fetch/API functions.

## Setup

```bash
bun add pinia @pinia/colada
bun add -D @pinia/colada-devtools
```

```js
// main.js
import { createApp } from "vue";
import { createPinia } from "pinia";
import { PiniaColada } from "@pinia/colada";

const app = createApp(App);

app.use(createPinia());
app.use(PiniaColada);
```

```vue
<!-- App.vue — devtools only, never shipped to production -->
<script setup>
import { PiniaColadaDevtools } from "@pinia/colada-devtools";
</script>

<template>
	<router-view />

	<pinia-colada-devtools />
</template>
```

## Default conventions

Use Colada for server state (not transport layer). Isolate API clients; keep cache keys and query logic in `src/queries/`.

Prefer feature folders once a resource has queries and mutations:

```
src/queries/auth/
├── index.js          # Public exports only
├── current-user.js   # Current user query + useCurrentUser()
└── login.js          # Login mutation + useAuth()
```

Import from feature folders, not implementation files:

```js
import { useAuth, useCurrentUser } from "@/queries/auth";
```

Name reusable definitions `*QueryOptions` / `*MutationOptions`; name live return values after resource/action:

```js
export const currentUserQueryOptions = defineQueryOptions({
	key: CURRENT_USER_QUERY_KEY,
	query: getCurrentUser,
});

const currentUser = useQuery(() => ({
	...currentUserQueryOptions,
	enabled: hasAuthToken(),
}));
```

Mental model:

- `currentUserQueryOptions` — reusable recipe: key + fetcher
- `currentUser` — live query state from `useQuery()`
- `userDetails` — derived data object exposed to components

Wrappers: use when removing repeated setup or exposing derived values. Auth: prefer token guards; use route middleware for access decisions, not preloading. Activate queries in components via enabled flag.

## Key factories

Centralise cache keys in query file. Parent keys create hierarchy: invalidating parent invalidates children.

```js
// src/queries/contacts.js
export const CONTACT_KEYS = {
	root: ["contacts"],
	byId: (id) => [...CONTACT_KEYS.root, id],
	byIdWithNotes: (id) => [...CONTACT_KEYS.byId(id), { notes: true }],
};
```

Invalidating `CONTACT_KEYS.root` invalidates all contacts queries; `CONTACT_KEYS.byId(id)` invalidates that contact and notes.

For singleton resources, keep keys simple:

```js
export const CURRENT_USER_QUERY_KEY = ["user"];
```

For collections, include every input that changes returned data:

```js
export const ALERT_KEYS = {
	root: ["alerts"],
	list: (siteId, filters) => [...ALERT_KEYS.root, "list", siteId, filters],
	byId: (alertId) => [...ALERT_KEYS.root, "detail", alertId],
};
```

## API patterns

Consult **[the Pinia Colada API guide](pinia-colada-api.md)** when choosing between `defineQueryOptions`, `useQuery`, `useMutation`, `defineMutationOptions`, `defineMutation`, `defineQuery`, `refresh()`, `refetch()`, `state`, and `asyncStatus`.

## Active queries

Active query: used by live Vue code via `useQuery()` or wrapper. Invalidation triggers refetch; inactive becomes stale.

## Editing fetched data

Keep unsaved edits in a local draft that starts empty. Show the fetched value until the first edit, then show the draft while background refetches update the query. Clear the draft after a successful save and refetch, so the form does not briefly show the old value. A failed save or refetch leaves the draft available for retry, and so does an edit made while the save was running.

```vue
<script setup>
import { useMutation, useQuery } from "@pinia/colada";
import { computed, ref } from "vue";
import { getContactById, updateContact } from "@/api/contacts";
import { CONTACT_KEYS } from "@/queries/contacts";

const contactId = "42";
const { data: contact, refetch: refetchContact } = useQuery({
	key: CONTACT_KEYS.byId(contactId),
	query: () => getContactById(contactId),
});

// The draft exists only after the person edits the name.
const draftName = ref(null);
// The form shows the draft when there is one, otherwise the fetched name.
const name = computed({
	get: () => draftName.value ?? contact.value?.name ?? "",
	set: (value) => {
		draftName.value = value;
	},
});

const { mutate: saveName } = useMutation({
	mutation: (newName) => updateContact(contactId, { name: newName }),
	// Keep the draft until the saved name is fetched back, and keep any edit
	// the person made while the save was running.
	async onSuccess(_data, savedName) {
		const result = await refetchContact();

		if (result.status === "success" && draftName.value === savedName) {
			draftName.value = null;
		}
	},
});
</script>

<template>
	<form @submit.prevent="saveName(name)">
		<label for="contact-name">Name</label>
		<input id="contact-name" v-model="name" />
		<button type="submit">Save</button>
	</form>
</template>
```

Do not copy query results into a ref with a watcher: each refetch can overwrite unsaved edits. Adapted from "Writable Derived State" by Playful Programming.

## Folder structure

```
src/
├── api/          # Raw fetch functions — no cache keys, no query logic
│   └── contacts.js
└── queries/      # Feature folders: keys + options + wrappers
    └── contacts/
        ├── index.js
        ├── list.js
        └── update.js
```

State management responsibilities:

- **Pinia stores** — UI state, user preferences, app-wide flags
- **Pinia Colada** — server data: fetching, caching, revalidation
- **Plain composables** — local shared state that doesn't need caching

## Advanced topics

- **[Advanced Pinia Colada patterns](pinia-colada-advanced.md)** — optimistic updates, infinite queries, paginated queries, query cancellation, SSR, Nuxt
- **[Pinia Colada plugins](pinia-colada-plugins.md)** — retry, delay, auto-refetch, cache persistence, query hooks, custom plugins
- **[Pinia Colada query cache](pinia-colada-query-cache.md)** — direct cache access, `invalidateQueries` variants, mutation cache

## Completion

For server-state changes that affect rendered UI, run [the accessibility checklist](../../../accessibility-stack/accessibility/references/checklist.md) before handoff.
