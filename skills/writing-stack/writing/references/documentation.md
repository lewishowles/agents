# Documentation

First decide who will read the document, what they already know, and what they came to do. Then decide what this document needs to provide alongside the project's other documentation. An introduction helps someone recognise the project; a quick start gets them to a useful result; a task guide supports a particular job; a reference answers precise questions; troubleshooting helps when a workflow fails. One document, including a README, can serve several of these purposes when its readers and the available docs call for it.

## Shape the reading path

When teaching a workflow, lead with the simplest useful example that represents how the reader will actually use the product. Give prerequisites before the step that needs them. Before a command, explain its purpose, significant example values, or working directory when the reader needs them to act. Afterwards, describe the result when that helps the reader check it or choose the next step; a line that merely announces a code block adds nothing. Keep a connected instruction together in prose instead of splitting one thought across headings, numbered steps, and snippets. Examples are easier to find when named and arranged by the job the reader wants to do.

Use headings that help readers find their next action or answer. Conventional headings such as Installation, Usage, and Configuration are fine when they do that job. Put optional features and exceptional cases beside the main path or later in the document when they would interrupt it, but place a warning or limitation where it affects a decision or correct use.

User-facing product docs speak for the product. Address the reader as "you" where useful; describe the library or component without "I" or "we". Explain what to do before describing internals, and state a benefit once rather than repeating it. A concrete contrast can make an abstract choice clear: ask for "the primary fill" rather than "purple 800". Use the project's established documentation components and conventions for links and technical names.

## Decide what belongs

For each existing detail, decide whether it stays, moves, or goes according to the document's purpose and the reader's needs. Accuracy, visibility in the code, or an earlier mention in the docs gives a detail no automatic place. Moving information into a new reference section or document solely to preserve it leaves the same burden for another reader. Apply the same judgement to reference docs: include the details needed to answer their questions. Follow the general guide's [fidelity section](general.md#fidelity-before-style) when deciding what must survive. If fuller docs already explain a feature, give readers a useful route to them instead of repeating the explanation. This is a choice about relevance, not a demand for short documents.

## READMEs

Open with what the project is and who it is for, then help a new reader get started or find the documentation for their need. A README may also hold tasks, reference details, or troubleshooting when it is the right home for them. State platform limits once without inventing alternatives for unsupported platforms. Keep internal decisions, history, and TODOs in the project's working records rather than the reader's entry point.

When the README owns the full installation or setup path, check that a new reader can follow it from a clean machine. When it assumes an existing project or environment, check the instructions against those stated assumptions instead.

## Editorial review

Before publishing, ask: Does the document have a clear purpose and serve the reader's goal? Does each detail belong here, somewhere else, or nowhere? Is the sequence useful, with assumptions stated before they matter? Are optional material and essential warnings placed where readers need them? Does fuller documentation make anything repetitive? Can one connected thought replace fragmented steps or headings? Do the prose and headings sound natural and scan well? Do the claims and instructions remain faithful to the product?

For concrete before-and-after examples of these editorial choices, see [Structural and editorial documentation examples](examples.md#structural-and-editorial-documentation-examples).
