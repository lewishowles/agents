---
name: frontend-design
description: >
  Use this skill for public-facing UI where visual quality matters; interactive overlays, menus, tooltips, animations or form validation; or design feedback on a screenshot ("feels off"). Covers typography, colour, surfaces, icons, motion, composition. Not for accessibility or performance.
---

# Frontend design

Before UI code, establish design direction. Aesthetic decisions are cheap upfront; mismatched typography and colour are expensive after implementation. For behaviour-only work, such as making a menu close on Escape, skip the design direction and decision sequence. Follow the browser target, and run the native-feature lookup below only when the JavaScript work matches one of its cases.

Never assert a CSS or web-platform feature's browser support or Baseline status from training memory; it ages fast. The MDN MCP server (live docs and browser-compat data) is configured but disabled by default: ask the user to enable it, then query it to confirm support before relying on it.

The default browser target is MDN Baseline: a feature with any Baseline badge, newly or widely available, may be used, and a feature marked Limited availability needs a fallback. A project's `AGENTS.md` can set a different target.

Before writing custom JavaScript for an overlay, menu, tooltip, animation, or browser form validation, search for a native HTML or CSS approach:

```sh
DISABLE_TELEMETRY=1 npx modern-web-guidance@latest search '<what you are building>'
```

The search prints matching guide IDs. Fetch the best match with `DISABLE_TELEMETRY=1 npx modern-web-guidance@latest retrieve <id>`, read the guide file it saves, and check its advice against the browser target above. If the command cannot run, for example because the network is blocked, skip the lookup, say so, and confirm support with the browser-support check above. The user has approved running modern-web-guidance (search and retrieve), so don't stop to ask before the download. The approval covers only this tool.

## Decision sequence

Work through in order. If an answer is missing, ask; don't guess.

1. **Purpose** — what must this page or component achieve? (inform, convert, demonstrate, delight)
2. **Tone** — what feeling should it produce? (confident, calm, playful, minimal, authoritative)
3. **Constraints** — existing brand tokens, design system, target platform, viewport range, motion preferences
4. **Differentiation** — what makes this distinct from the generic version?
5. **Code** — only then, reach for the editor

An established product, platform, or design system takes precedence over this skill's taste defaults. Reuse its components, tokens, typography, palette, layout, and interaction patterns unless the user requests a new direction or project evidence shows that a choice is accidental or stale. A common style is not wrong merely because it is common.

For greenfield or explicitly brand-defining work, if (4) is "nothing yet", resolve it before proceeding. An existing product can choose consistency as the correct outcome; a new visual direction needs a reason.

## Typography

Choose type that reflects tone, not type that avoids controversy.

- **For greenfield work, question familiar default pairings**: Inter + anything or Roboto + anything can signal that no product-specific choice was made
- Pick scale intentionally: modular ratio (1.25, 1.333, 1.5)
- Limit to two typefaces: one for display/headings, one for body. Use weight and size before a third face
- Line height: 1.4–1.6 for body, 1.1–1.2 for large display headings
- Measure (line length): 60–75 characters for body, unconstrained for short display
- Use `text-wrap: balance` for short headings that break across lines, and `text-wrap: pretty` for short body text where a lone final word looks awkward. Leave long passages to normal wrapping
- Use `font-variant-numeric: tabular-nums` for changing figures such as timers and counters so digit widths do not shift the layout
- On macOS, consider `-webkit-font-smoothing: antialiased` at the root when the chosen typeface renders too heavy; then confirm that thin weights and small sizes stay legible

## Colour

Colour should carry meaning, not just decoration.

- Start from purpose: medical dashboard needs restraint; food brand can be saturated
- Establish a palette: one dominant hue, one accent (used sparingly), neutral surface tones
- **Contrast is non-negotiable**: 4.5:1 body text, 3:1 large text and UI (WCAG AA). Check light and dark variants
- For a greenfield palette, question purple-blue or teal-green gradients unless the product gives them a clear reason
- If using a gradient, ensure clear directional rationale (light source, brand direction)
- When the project's primary colour can be themed, refer to it by role (`primary-600`), never by hue (`purple-600`). Derive related shades from it or from transparent white or black, and let the text colour on top be overridden in case white fails contrast

## Surfaces

- Use a border when an edge explains structure, such as a divider, table boundary, or input outline. Use a shadow when a card, button, or floating panel needs to read as raised
- For a subtle raised surface in light mode, layer a transparent one-pixel ring, a close shadow, and a wider faint shadow. In dark mode, a single low-opacity ring usually reads more clearly than stacked dark shadows. Use the project's surface colours and opacity tokens, redefined per theme, and its own dark-theme switch; the media queries below stand in for whichever class, attribute, or query the project uses:

```css
.raised-surface {
  box-shadow:
    0 0 0 1px var(--surface-ring),
    0 1px 3px var(--surface-near-shadow),
    0 4px 10px var(--surface-far-shadow);
}

@media (prefers-color-scheme: dark) {
  .raised-surface {
    box-shadow: 0 0 0 1px var(--surface-ring);
  }
}
```

- For closely nested rounded surfaces, set the outer radius to the inner radius plus the padding between them. When the gap is large enough that they read as separate surfaces, choose each radius independently
- Give non-interactive images a low-opacity, one-pixel inset outline to separate their edges from the background. Use pure black in light mode and pure white in dark mode, with opacity supplied by the design tokens; keep this separate from any keyboard focus outline

```css
.image-frame {
  outline: 1px solid rgb(0 0 0 / var(--image-outline-opacity));
  outline-offset: -1px;
}

@media (prefers-color-scheme: dark) {
  .image-frame {
    outline-color: rgb(255 255 255 / var(--image-outline-opacity));
  }
}
```

- Check icon-and-text buttons and uneven glyphs by eye at their rendered size. Correct an asymmetric icon's SVG path or view box first; if the whole button still looks off, move a little logical inline padding from the icon side to the text side so the total width, and the hit area, stay the same

## Iconography

- Match an icon's stroke weight to the weight of adjacent text, and check both together at the final rendered size
- Use one SVG with `currentColor` for colour changes across hover, selected, and disabled states. Let the control's existing colour tokens set each state instead of maintaining separate recoloured assets

## Motion and animation

Motion should reinforce meaning, not demonstrate capability.

- Define motion vocabulary before animating: what enters, leaves, transitions?
- Prefer `transform` and `opacity`; avoid layout properties (`width`, `height`, `padding`, `top`/`left`)
- Use the project's motion tokens for durations, and keep small responses quicker than component and page entrances. Without tokens, start from 100–150ms for micro-interactions, 200–350ms for component transitions, and 400–500ms for page-level changes
- Easing: ease-out for entrance (fast start, gentle stop); ease-in for exit; ease-in-out for reversible
- Use CSS transitions for interactive states so a hover, toggle, or open panel can reverse from its current position. Reserve keyframes for a sequence that runs once
- Make exits quieter than entrances, with less movement and a shorter duration; skip an exit when it conveys no useful change
- Stagger the entrance of a few meaningful groups only when their order establishes hierarchy, such as an initial hero or success state. Repeated controls and routine state changes should respond together
- If a press uses scale for feedback, keep it at `scale(0.95)` or larger and let a transition restore it on release
- Give frequent interactions, such as hovers and typing, instant or very small feedback rather than a custom animation
- Keep a visible static cue for every state that uses motion, such as a checkmark, a changed label, or a visible border, so the state remains understandable without animation
- Always provide `prefers-reduced-motion` fallbacks: remove or replace animations, don't just slow them
- Keep the browser's own scrolling. Don't add a smooth-scrolling or scroll-hijacking library, such as Lenis: its custom easing and inertia feel wrong to many people and often break scrolling by keyboard and assistive technology

## Layout and composition

- Establish grid before placing elements. 8pt grid (or 4pt for dense UIs) enforces rhythm
- Use whitespace as design, not just padding to fill
- Hierarchy should read in 3 seconds: primary, secondary, tertiary?
- Avoid symmetrical layouts by default: asymmetry creates tension; symmetry signals formality. Choose deliberately
- For heroes: lead with specific claim, not generic value prop. "Build accessible Vue components in minutes" beats "The modern component library"

## Greenfield anti-pattern prompts

Use these only when the product has no established visual owner or the user asks for a new direction. They are prompts to check whether a choice is deliberate, not reasons to override an existing brand, platform, or design system.

| Pattern to question                    | Risk                                                 | Instead                                                                         |
| -------------------------------------- | ---------------------------------------------------- | ------------------------------------------------------------------------------- |
| Inter as default body font             | Ubiquitous; signals no decision was made             | Outfit, DM Sans, Fraunces, Syne, or a system stack used deliberately            |
| Purple-to-blue gradient hero           | Most common SaaS pattern of the last five years      | Derive colour from purpose; one strong hue beats a gradient                     |
| Card grid on white background          | Looks like a template                                | Vary density, use full-bleed sections, break the grid intentionally             |
| `transition: all`                      | Animates layout properties and causes jank           | Animate explicit properties: `transform 200ms ease-out, opacity 200ms ease-out` |
| Placeholder copy ("Lorem ipsum")       | Obscures whether layout works for real content       | Use real or realistic content from the start                                    |
| "Flat" icons with no weight system     | Inconsistent visual density across UI                | Pick one icon set; use consistent stroke width and optical size                 |
| Centred body text beyond short tagline | Hard to read; signals "I saw this on a landing page" | Left-align body copy; centre sparingly for display-sized single lines           |

## Reviewing an existing interface

Judge the interface against the rules above, in its own design system, and report only what the supplied evidence shows.

- A **screenshot** shows one viewport, theme, and state. It supports surface edges, nested radii, image outlines, icon and text alignment, text wrapping, figure alignment, and icon weight. It cannot show hover, focus, press, right-to-left behaviour, or motion.
- A **rendered page or set of captures** adds the states, viewports, and themes it actually shows. A live URL alone proves nothing about rendering: use `page-to-markdown` for structure, then ask for a screenshot or a `web-audit` report before making a rendered claim.
- **Source** shows token use, surface and image-outline construction, icon assets, `transition: all`, press scale, static state cues, and reduced-motion fallbacks. It does not show how the interface looks; pair it with rendered evidence for visual findings.
- A **recording** shows interruptible responses, entrance and exit, stagger, and motion restraint for the actions it captures. It cannot show CSS properties or tokens.

State the evidence you had. Mark each applicable check the evidence cannot support **Not verified**, naming what would settle it, and never turn an unverified check into a finding or a pass. Record the location and evidence for each issue and cite the rule above; do not infer a defect from a missing view or from taste alone. Send focus visibility, reduced motion, and touch-target size to the [accessibility auditing guide](../../accessibility-stack/accessibility/references/auditing.md), and leave compositor properties and `will-change` to a performance review.

Group repeated instances, order findings by their effect on clarity, consistency, and interaction, and give a specific change for each. In a quick triage, report the most important findings first and leave out minor polish; in a full report, include every finding the evidence supports. Use the report shapes and severity scale in the accessibility auditing guide, replacing its WCAG criterion with the rule cited; reserve **Blocker** for an issue that hides a primary action or state.

## Completion gate

Before handing off to implementation, confirm:

- Typography scale and typefaces documented (or using existing tokens)
- Colour palette defined with contrast ratios checked
- Motion vocabulary described (or "no animation")
- Design reviewed at narrowest and widest breakpoints
- Checked against accessibility skill: keyboard access, focus, colour contrast, reduced-motion

---

_Adapted from the Anthropic Claude Code frontend-design skill (MIT). Reworded and extended._

The visual-owner precedence adapts ideas from Benjamin Stelzer's `scoville-ui-anti-ai-slop` skill, MIT licensed.

The surface, type, icon, and motion rules draw on Jakub Krehel's `make-interfaces-feel-better` skill, MIT licensed.
