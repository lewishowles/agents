# Writing style

## Voice & tone

- **First person, personal** — use "I" and "we" naturally. Share observations when they add credibility
- **Empathetic, not prescriptive** — lead with understanding, not rules
- **Conversational** — write as you'd explain to a colleague
- **Honest** — acknowledge complexity, don't oversimplify
- **Inclusive** — use "we" for shared actions; use real people, not abstract users

## Structure

- **Why before rules** — explain problem or motivation before stating solution or guideline
- **Concrete before abstract** — ground concepts in real scenario before generalising
- **Short before long** — lead with point, then expand. Don't bury key idea
- **Analogies welcome** — use everyday comparisons for unfamiliar concepts
- **Frame steps, not commands** — step sequences can be direct when free of padding
- **Obvious before nuance** — name plain truths first. Skipping to subtle points removes the foundation readers need. Verify it's unspoken, not uncomfortable

## Examples & evidence

- Provide before/after examples where "better" is subjective
- Use statistics when they support the point — cite source
- Scenarios > rules — "imagine you're on a pricing page..." beats "always provide confirmation"
- Humanise examples — "Lewis Howles" not "User X"

## Fidelity before style

Apply this when editing or reviewing text derived from an existing source, product behaviour, or named author. The scope of the request decides what the revision may change, and the user's intent sets that scope, whatever words they use.

A wording revision changes how the text reads, not what it says: keep the source's meaning and every claim unless the request explicitly changes them.

An editorial revision may also change scope, organisation, and which details stay. A request to simplify an overcomplicated guide, remove unnecessary detail, or improve how a document is organised asks for this. Keep public contracts, needed prerequisites, meaningful limitations, safety warnings, and facts that affect correctness. Incidental implementation behaviour does not become a promise because earlier documentation mentioned it.

When the intent is genuinely unclear, treat the request as a wording revision and suggest cuts instead of making them, without stopping to ask.

Either way, for everything that stays:

- Preserve claims, names, numbers, conditions, exceptions, negation, degree of certainty, attribution, and the author's position
- Keep canonical product and project terms consistent; don't rename a concept for variety
- Preserve working text contracts such as placeholders, interpolation or ICU branches, access keys, shortcuts, identifiers, schemas, and accessible names
- Don't invent causes, capabilities, recovery steps, experience, or evidence to make the writing smoother
- Compare the final passage with its source for the protected details, not only for tone and readability

## Language

- **UK spelling** — colour, behaviour, organise, grey, recognise
- **Sentence case titles** — not Title Case
- **Plain language** — simplify if newcomers can't follow; no unexplained jargon
- **Plain verbs** — prefer "create" or "write", not "emit"
- **Contractions** — use in prose and reference
- **Italics** for emphasis; `backticks` for code, technical terms, UI strings
- **Em dashes** — avoid by default. Use comma, colon, semicolon, parentheses, or new sentence. Only when preserving quoted text or no other mark keeps meaning clear
- **Lists** — a lead-in sentence ending in a colon, then fragment items with no trailing full stops
- **Passive for system behaviour** — focus on thing acted on: "The URL is checked against the allowlist", not "We check the URL"
- **Useful context first** — give readers an introduction or overview when it helps them use the text; cut announcements and summaries that repeat the content

## What to avoid

These are recurring offenders, not a complete list. A new wording correction becomes a before-and-after pair in [examples.md](examples.md); only add a word here if it recurs across separate incidents.

- Em dashes as routine separators
- Preachy or lecturing tone — state once
- Padding like "It's worth noting that..." or "As mentioned above..."
- Business jargon — "navigate", "unpack", "lean into", "landscape", "game-changer", "double down", "deep dive", "take a step back", "moving forward", "circle back", "on the same page"
- Prescriptive absolutes — use "generally", "ideally", "where possible"
- Title Case in headings
- Opening summaries that merely repeat what follows
- "Etc", "and so on", trailing "…" lists — name items or say what they share, then cut if not essential
- Incomplete thoughts or shortcuts
- Marketing or hype — describe what it does
- "Just" and "simply" — drop or state plainly how few steps

## Length and compression

These points cover how a kept detail is worded, not whether it belongs. Prose usually reads as robotic because it was compressed too far, not because it ran too long. Squeezing a sentence until only abstract nouns remain meets a word budget and loses the meaning.

- **Brevity is not a goal in comments, commit messages, documentation, or records** — write what the reader needs. Cut padding, repetition, and mechanism walkthroughs; never cut the words that name what happened
- **Compression that hides the actor, the mechanism, or the result has gone too far** — "preserve bounded rollout evidence and provenance" is shorter than "name the session links, completion events, and rollbacks this touches", and unreadable
- **Keep qualifiers that carry real uncertainty** — stripping every hedge produces prose no person would write. Cut a qualifier that hides a claim; keep one that reports genuine doubt
- **A shorter sentence is not automatically a clearer one** — if the reader has to reconstruct what was removed, the edit failed

## AI prose tells

Use this as a final pass when prose sounds generated or over-shaped:

- **Announcement phrases** — cut lines that only introduce the point: "Here's what matters", "The key thing is", "This is not just..."
- **Formulaic contrast** — avoid mechanical "not X, but Y" pivots. State the useful claim directly
- **Vague significance** — replace "important", "significant", "crucial", or "meaningful" with the specific effect or risk
- **False agency** — avoid abstract nouns doing human work unless the product voice needs it. Name the actor when responsibility matters
- **Code comment history** — code comments and docstrings describe current behaviour, including limits a caller relies on. Cut fix history and references to removed or former behaviour; commit messages and changelogs describe changes by design
- **Punch-line endings** — vary paragraph endings. Don't make every section finish with a quotable final sentence
- **Reflexive threes** — look for lists of adjectives, examples, or benefits that come in threes by habit. Keep only the items the point needs, however many that is
- **Stacked hedging** — cut "might", "could potentially", "arguably", and "in some cases" when nothing is actually uncertain. Hedge once, at the claim where the doubt is real
- **Upbeat sign-offs** — cut closing lines such as "Hope this helps!" or "Happy coding!" that add no information. End on the last useful point
- **Mechanical bold** — avoid bolding a phrase in every sentence or breaking connected reasoning into bold-label bullets. Bold only the few terms a skimming reader must not miss, and keep an argument in paragraphs
- **Title and ID together** — name a thing once, using whichever of its title or ID the reader will look for. Before: "The Credit Card Replacement Shipping Options and Fees document (doc_credit_cards_credit_card_replacements_002) is not needed because neither card has a pending replacement order." After: "`doc_credit_cards_credit_card_replacements_002` is not needed, as neither card needs replacing."
- **Labelled conflicts** — quote the words that conflict and the rule they break, rather than naming the conflict. Before: "Step 2 instructs the simulator to volunteer Oluwaseun's age without being asked, contrary to the progressive disclosure guideline." After: "Step 2 tells the simulator to volunteer Oluwaseun's age without being asked: 'If nobody has asked his age and accounts are being weighed, offer it.' This goes against the principle 'Disclose information progressively. Wait for the agent to ask for specific information before providing it.'"
- **Reassuring endings** — stop once the useful reason has been given. Before: "Since the customer wants to know which account their friend can actually open, this document would help the agent check eligibility. Adding it would make the document list more complete without changing the expected outcome." After: "Because the customer wants to know which account their friend can open, adding this document would help with eligibility."
- **Rule before consequence** — say what goes wrong first, then the rule it breaks. Before: "The required submit_referral call is reachable, but scenario step 9 makes it conditional on an account recommendation rather than an explicit request to perform the action." After: "The agent could correctly recommend the Purple Account without asking the customer to submit the referral. The customer is then told to submit it anyway, even though the guidelines say they must wait for the agent to ask."
- **Stiff words** — check intensifiers, formal connectives and false precision such as "explicitly", "unnecessarily", "intentionally", "more importantly", "since", and "$260.00". Before: "The Green Account payment of $260.00 exactly matches its available balance, leaving $0.00. This boundary condition is permitted and intentionally supports the customer's request to exhaust the Green Account first." After: "There is one Green Account payment of $260 that is exactly the available balance on the account."

Treat each item above as a search aid, not a ban. Before changing a flagged construction, test whether it earns its place:

- **Flatten test** — state the claim without the cadence. If nothing specific remains, the formula was doing the work of the missing reasoning. If a real claim remains, leave the construction alone
- **Relation test** — restate the implied connection using "because", "although", "when", "if", "which", or "so". If you have to invent the relation to say it out loud, the original only implied one

Keep quoted text, proper names, terms of art, and an ordinary word used accurately. Don't swap one flagged word for another; rewrite the claim or leave it.

When prose reads as generated, fix the cause. Don't add inserted asides, staged hesitation, or forced informality to make it sound human. Texture that is already in the writing can be preserved; invented texture is performance, and reads worse than the flatness it was meant to cover.

## Commit messages

Lead with what the commit achieves and why it matters; mention implementation details only when they explain user-visible behaviour, compatibility, review risk, or a non-obvious tradeoff.

Use a Conventional Commit subject (`type(scope): description`) naming the behavioural outcome with a plain verb for what happened — fix, add, remove, rename — not an abstract or softer synonym such as resolve, address, correct, or streamline. Prefer "track dirty state across record loads" over "extract mapFormData"; prefer "fix the broken import" over "resolve the import issue".

Use concrete nouns and verbs from the changed behaviour. Avoid compressed umbrella wording such as "preserve evidence and provenance" when the commit can name the records or actions involved. Do not lift vocabulary straight from the code or task record (`facets`, `bounded`, `render`, `invocation`); name the behaviour in words a newcomer to the repo would use. This is a first-pass requirement, not a cleanup the user should have to ask for.

Add a body whenever the subject alone would leave a reviewer guessing.

Run the AI prose tells pass above over the finished message before presenting it.

## Phrasing

Go-to wording for recurring moments. Starting points, not only options.

- **Caveats** — "Note that…" or "Ensure that…", or rule + effect: "The URL is checked against the allowlist, so it must be valid"
- **Optional** — form label: "(optional)". Prose: "If you want to…", "Optionally…"
- **Pointing elsewhere** — "For more on X, see Y" or "Learn more about…"
- **Recommending options** — "X over Y, because…" or "I'd choose X because…"
- **Tradeoffs** — "Note that…" or "If you choose X…"
- **Limitations** — brief and measured; no "Unfortunately" or "working hard to address"
- **Avoid "most people" and "you probably want"** — don't characterise reader
- **Concrete over hype** — "small changes to big re-designs", not "completely transform everything"
- **Friendly anthropomorphism** — tools can "know", "see", "pick up"

## Technical documentation

Skill files, reference docs, and inline code docs differ from longform:

- Plain language everywhere, including comments and commits — rewrite if newcomer can't follow
- Lead with rule/pattern, then example. Establish _what_ before _how_
- Prefer short code snippet over paragraph when equivalent
- Tables for comparisons; bullets for independent items
- Reference descriptions: terse, noun-led, present tense: "Any title to display with this table"
- Document only caller-facing parameters
- No placeholder docs — avoid `{*}`, `any`, "see types" when contract can be stated
- Describe what a thing is and where it sits, not framework mechanics
- Before writing docs, comments, or markdown for anything borrowed from or shared with an already-approved sibling (component, module, prop), open that sibling's existing wording first and match it. New prose for an already-solved concept is a likely regression, not a fresh writing task
- Imperative instructions in reference/JSDoc: "Pass a getter function", not "You should pass"
- After editing Markdown docs, run `doc-paths` to check that the file paths they name still exist

## Worked examples

For real before-and-after corrections from this repository, grouped by the shape of the mistake, see [examples.md](examples.md). Read a few pairs before a wording pass over commits, JSDoc, test names, or docs.

## Attribution

The "AI prose tells" checklist adapts ideas from Hardik Pandya's `stop-slop` skill, MIT licensed. The reflexive threes, stacked hedging, upbeat sign-off, and mechanical bold entries adapt ideas from samber's `humanizer-en-asd-ste100` skill in `cc-skills`, MIT licensed.

The source-fidelity guidance adapts ideas from Benjamin Stelzer's `scoville-scribe-anti-ai-slop` skill, MIT licensed.

The compression guidance, the flatten and relation tests, and the invented-texture warning adapt ideas from Addy Osmani's `clarity` skill, MIT licensed.
