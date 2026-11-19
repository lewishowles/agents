# Building accessible interfaces

WCAG AA baseline; AAA where feasible. Inaccessible = incorrect. Covers blind/low-vision, colourblind, keyboard-only, neurodivergent, and plain-language users.

WCAG criteria define outcomes, not one required implementation. Guidance labelled **Preferred technique**, **Project default**, or **Platform guidance** may name one way to meet a criterion or deliberately exceed WCAG. Do not report those items as normative conformance requirements.

Never assert a feature's browser or assistive-tech support from training memory; it ages fast. The MDN MCP server (live docs and browser-compat data) is configured but disabled by default: ask the user to enable it, then query it to confirm support before relying on it.

## Visual

- **Colour contrast (WCAG 1.4.3 and 1.4.11)**: min 4.5:1 for normal text and 3:1 for large text; meaningful UI boundaries, states, and graphical objects need 3:1 where the criteria apply. Use colorcontrast.app
- **Don't rely on colour alone (WCAG 1.4.1)**: provide another visual cue, such as text, an icon, shape, or pattern
- **Text readability**: line-height ~1.5, line length ~65 chars, readable font sizes
- **Responsive design (WCAG 1.4.10)**: reflows at 320 CSS px or 400% zoom without losing content or functionality; allow two-dimensional scrolling where the content requires it, such as data tables. **Project default**: keep it navigable below 250px wide where practical
- **Robust text layout**: set `min-width: 0` in flex/grid children with long text; choose wrapping, truncation, or scrolling deliberately
- **Images**: set dimensions or aspect ratio so layout does not jump. Lazy-load below-fold images

## Content & copy

- **Clear language**: no jargon; assume zero context. Provide hints and links
- **Descriptive links & buttons**: link text explains action alone. Not "Delete" — "Delete user Lewis Howles". Not "Learn more" — "Visit MDN docs for the `button` tag"
- **Confirmation & reassurance**: show chosen option (e.g. plan name). Success messages use identifiable info: "User 'Lewis Howles' successfully deleted", not generic text
- **Vue components**: prefer `@lewishowles/components`. Follow the Vue skill and check live component docs

## Documentation

- Treat accessibility fixes as bug fixes, not features
- Document accessibility only when a user-facing workflow, API, configuration, or support need changes. Internal accessibility mechanics need no README note.

## Structure & semantics

- **Preferred technique — heading hierarchy**: nest headings logically and avoid forward rank skips where possible. Use the correct level; change appearance if needed. Looks like a heading → make it a heading
- **Landmark regions**: use `main`, `article`, `aside`, `nav`
- **DOM order matches visual order**: tab order should match screen layout. Focus must not jump backwards

## Images & media

- **Alt text**: describes image, not "image of". Decorative: `<img alt="" />`
- **Complex images (charts)**: provide a definition-list legend or narrative findings
- **Video & audio**: captions/transcripts
- **No autoplay**: respects data/battery and gives control

## Interaction

- **Keyboard access**: every action works by keyboard. For drag-drop, provide button alternative. Focusable selectors: see code-style
- **Visible focus**: show keyboard focus with ring indicator; never remove outline. After delete, move focus sensibly (next row, not page top)
- **Focus after errors**: after failed form submission, move focus to the error summary or first invalid field
- **Preferred technique — bypass repeated blocks**: use a skip link such as `<a href="#main">Skip to main content</a>` with `<main id="main" tabindex="-1">`, or another valid mechanism such as headings or landmarks
- **Project default — motion**: respect `prefers-reduced-motion`. Enable smooth scrolling and view transitions only inside `@media (prefers-reduced-motion: no-preference)`. In scripts, check `matchMedia('(prefers-reduced-motion: reduce)')` before calling `document.startViewTransition()` or passing `behavior: 'smooth'` to `scrollIntoView()` or `scrollTo()`. Reduce non-essential motion without shrinking every animation to a near-zero duration, which can hide state changes. This also supports WCAG 2.3.3 AAA where interaction-triggered motion is non-essential
- **Transitions**: avoid `transition: all`; animate explicit properties with reduced-motion fallbacks
- **Project default — timing**: messages do not auto-dismiss. WCAG 2.2.1 permits time limits when users can turn them off, adjust them, extend them, or an exception applies
- **Project default — touch targets**: aim for 44×44px. The WCAG 2.5.8 AA floor is 24×24 CSS px, with spacing and other exceptions
- **Modal pattern**: open a native `<dialog>` with `showModal()` so the browser keeps focus within it, moves focus in and restores it on close. When a native dialog is impossible, make the background `inert` while the custom dialog is open. For the custom dialog, save `document.activeElement`, move focus in and restore focus to the trigger or the next logical element on close. Avoid hand-written Tab traps. Follow the APG modal dialog pattern
- **Popups and menus**: prefer `popover="auto"` for light-dismiss popups and menus, and `<dialog>` for modal content, instead of fixed overlays with manual outside-click handlers. A popover does not trap focus. Avoid `popover="hint"` for now; Safari does not support it
- **Keyboard contract for interactive widgets** (dropdowns, menus, tabs, comboboxes): Arrow keys navigate; Enter or Space activates; Escape cancels/closes. Match [ARIA authoring practices](https://www.w3.org/WAI/ARIA/apg/patterns/)
- **Dialog name**: give a native `<dialog>` an accessible name with `aria-labelledby` pointing at its heading. A custom dialog needs `role="dialog"` and an accessible name; use `aria-modal="true"` only when the rest of the page is actually inert

## Forms & inputs

- **Label association**: `<label for="inputId">` → `<input id="inputId">`, or wrap. Never placeholder alone
- **Input type and mode**: use most specific `type`, `inputmode`, and `autocomplete` for expected data
- **Grouped inputs**: `<fieldset>` + `<legend>` for radio, checkboxes, related fields
- **Preferred technique — help text & instructions**: put persistent format hints in visible text before the field and link them with `aria-describedby="helpId"`. Do not rely on placeholders for instructions
- **Preferred technique — validation & errors**: show validity errors when `:user-invalid` matches, after the person has interacted with the field. While an error is visible, set `aria-invalid="true"` and add its id to both `aria-errormessage` and `aria-describedby`. When it clears, remove `aria-invalid`, `aria-errormessage` and the error id from `aria-describedby`, while keeping any hint id. For multi-error forms, add an error summary linked to fields
- **Autocomplete attributes**: `autocomplete="email"`, `autocomplete="password"`, `autocomplete="current-password"` — helps password managers, reduces friction
- **Error recovery**: don't clear form on error. Let user fix and resubmit

When the email error is visible:

```html
<label for="email">Email address</label>
<p id="email-help">Use an address like name@example.com.</p>
<input
  id="email"
  type="email"
  required
  autocomplete="email"
  aria-describedby="email-help email-error"
  aria-invalid="true"
  aria-errormessage="email-error"
/>
<p id="email-error">Enter an email address in the correct format, like name@example.com.</p>
```

```html
<dialog aria-labelledby="delete-title">
  <h2 id="delete-title">Delete project?</h2>
  <p>This removes "Website refresh" and can't be undone.</p>
  <button type="button">Cancel</button>
  <button type="button">Delete project</button>
</dialog>
```

## Dynamic content & updates

- **Status messages (WCAG 4.1.3)**: make outcomes, application state, progress, and errors programmatically determinable without moving focus. Use the semantic element or role that matches the message, such as `<output>`, `role="status"`, `role="alert"`, `role="log"`, or `aria-live`
- **Preferred technique — live regions**: use `aria-live="polite"` for non-urgent messages and `assertive` only when interruption is necessary. Add a label only when it gives the region useful context
- **Screenreader-only content**: `.sr-only { position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(1px, 1px, 1px, 1px); }` — hidden visually, announced to assistive tech

## Controls

- Icon-only buttons need an accessible name via visible text, `aria-label`, or `aria-labelledby`
- Use `aria-label` and `aria-labelledby` only when the element's implicit or explicit role supports an author-provided name. Prefer visible or visually hidden text, and don't add ARIA names to paragraphs, generic spans/divs, or presentational content
- Do not put click handlers on non-interactive elements when button/link is correct semantic control
- Do not block paste in form fields
- Destructive actions need confirmation, undo, or both
- **Accessible names built from multiple pieces of state** (tree nodes, list rows, grid cells): put the most important disambiguating information first, not last — a screen reader user often stops listening once they've heard enough to act. Don't rely on visual position or component configuration to convey what the label prioritises in speech

## Semantics & structure (expanded)

- **Tables**: `<table>` + `<caption>`, `<thead>` + `<th scope="col">`, `<th scope="row">`
- **Lists**: `<ul>` unordered, `<ol>` ordered, `<dl>` definition lists. No div/paragraph fake lists
- **Abbreviations**: `<abbr title="full text">` for acronyms
- **Language tag**: `lang="en"` on `<html>`. Use `lang="cy"` or `lang="fr"` where content switches
- **Navigation & landmarks**: use `<nav>`, `<main>`, `<aside>`, `<article>`

## Quick-reference checklist

PR-pasteable checklist: [`checklist.md`](checklist.md).

## Before handoff

Review changed UI against [`checklist.md`](checklist.md), fix issues found, and state which checks were actually performed. Report WCAG outcomes separately from preferred techniques and project or platform defaults. Passing the checklist or an automated scan does not prove WCAG conformance; manual and assistive-technology testing may still be needed.

## Content warnings & safety

- **Flashing & strobing**: max 3 flashes/second in any 1-second window. Test GIFs, videos, carousels
- **Content warnings**: flag violence, self-harm, abuse, graphic medical, trauma triggers before user encounters. Give visibility control

## Attribution

The distinction between normative WCAG requirements and house rules adapts the compliance-profile model from [fecarrico/A11Y.md](https://github.com/fecarrico/A11Y.md), MIT licensed.

The dialog, form and motion guidance adapts [Top 10 things AI gets wrong in web development](https://developer.chrome.com/blog/top-10-things-ai-gets-wrong-in-web-dev) and [Modern Web Guidance](https://github.com/GoogleChrome/modern-web-guidance), both [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
