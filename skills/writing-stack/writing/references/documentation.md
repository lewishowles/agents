# Documentation

First decide who will read the document, what they already know, and what they came to do. Then decide what this document needs to provide alongside the project's other documentation. An introduction helps someone recognise the project; a quick start gets them to a useful result; a task guide supports a particular job; a reference answers precise questions; troubleshooting helps when a workflow fails. One document, including a README, can serve several of these purposes when its readers and the available docs call for it.

## Shape the reading path

When teaching a workflow, lead with the simplest useful example that represents how the reader will actually use the product. Give prerequisites before the step that needs them. Before a command, explain its purpose, significant example values, or working directory when the reader needs them to act. Afterwards, describe the result when that helps the reader check it or choose the next step; a line that merely announces a code block adds nothing. Keep a connected instruction together in prose instead of splitting one thought across headings, numbered steps, and snippets. Examples are easier to find when named and arranged by the job the reader wants to do.

Use headings that help readers find their next action or answer. Conventional headings such as Installation, Usage, and Configuration are fine when they do that job. Put optional features and exceptional cases beside the main path or later in the document when they would interrupt it, but place a warning or limitation where it affects a decision or correct use.

User-facing product docs speak for the product. Address the reader as "you" where useful; describe the library or component without "I" or "we". Explain what to do rather than how the product works inside; internals belong in contributor docs. State a benefit once rather than repeating it. A concrete contrast can make an abstract choice clear: ask for "the primary fill" rather than "purple 800". Use the project's established documentation components and conventions for links and technical names.

## Decide what belongs

For each detail, including any you add, decide whether it stays, moves, or goes according to the document's purpose, the reader's needs, and whether it will stay true without upkeep. Accuracy, visibility in the code, an earlier mention in the docs, or finding it while checking the implementation gives a detail no automatic place: checking tells you whether a claim is true, not whether this reader needs it. Moving information into a new reference section or document solely to preserve it leaves the same burden for another reader. Apply the same judgement to reference docs: include the details needed to answer their questions. Follow the general guide's [fidelity section](general.md#fidelity-before-style) when deciding what must survive. If fuller docs already explain a feature, give readers a useful route to them instead of repeating the explanation. This is a choice about relevance, not a demand for short documents.

If the product is awkward, surprising or doesn't do what the docs say, the product needs fixing. Report the problem and propose that fix. Don't document the behaviour, a workaround, or what the product doesn't do, and don't move that detail to another section. Correct or delete any wrong text and add nothing in its place. If readers could lose data or can't finish without a warning, ask the human before adding one.

## Documenting a change

When adding one change to an existing page, read the section where readers would look and any earlier explanation of the feature. Put the new entry in that section, and recheck the placement of earlier text you extend. Never put a description of the feature inside step-by-step instructions; change the steps only when the change alters what readers do.

Say what the feature or option does and what readers need to know or do before using it. Leave out how it works, internal details, design decisions, and generated formats or output that readers do not need to use. Some changes need no new docs. Let the amount follow the change: an option may need a table row; a feature may need a sentence or, when the reader needs it, a paragraph.

When readers must create or write something whose contents are not obvious, show a short example they can adapt. For example, when readers write their own YAML file to set labels, show a few lines of it.

## READMEs

Open with what the project is and who it is for, then help a new reader get started or find the documentation for their need. A README may also hold tasks, reference details, or troubleshooting when it is the right home for them. State platform limits once without inventing alternatives for unsupported platforms. Keep internal decisions, history, and TODOs in the project's working records rather than the reader's entry point.

When the README owns the full installation or setup path, check that a new reader can follow it from a clean machine. When it assumes an existing project or environment, check the instructions against those stated assumptions instead.

## Editorial review

Before publishing, ask: Does the document have a clear purpose and serve the reader's goal? Does each detail belong here, somewhere else, or nowhere? Is the sequence useful, with assumptions stated before they matter? Are optional material and essential warnings placed where readers need them? Does fuller documentation make anything repetitive? Can one connected thought replace fragmented steps or headings? Do the prose and headings sound natural and scan well? Have you checked every claim you kept, reworded or added against the relevant evidence, including its conditions and how certain it is?

Before an editorial revision of an existing document, read [Structural and editorial documentation examples](examples.md#structural-and-editorial-documentation-examples): they show these choices applied to a real guide.
