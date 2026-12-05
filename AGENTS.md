# Agent guide for pq-sphinx

pq-sphinx is KEM Sphinx for Lightning: the BOLT 4 onion packet with its
key blinding replaced by one KEM ciphertext per hop, written so that the KEM
can be swapped. This file is the schema for the documentation and the rules
for the code. Read it before changing either.

## Start here

`docs/next.md` is the handoff: where the tree is, the rulings already made,
what is deliberately open, and what to do next. Read it before planning.
Rewrite it when you finish a body of work.

`docs/execution.md` is how work gets done and verified here, and the
hazards that have already cost time. Read it before delegating work or
trusting a green gate.

## Layout

```text
README.md          Short entry point for humans.
AGENTS.md          This file. CLAUDE.md imports it.
*.go               Package pqsphinx: the packet format.
kem/               The KEM interface and its implementations.
cmd/onionsize/     Prints the packet size tables.
testdata/          Test vectors.
docs/
  next.md          The handoff.
  execution.md     How work is done and verified.
  notebook.md      Dated lab notebook, append-only.
  architecture.md  The code as it is, with diagrams.
  spec/            The normative wire format.
  formal/          The formal verification plan, and later the models.
  adr/             Decision records, append-only numbering.
  index.md         Catalog of every wiki page. Read this first.
  log.md           Append-only record of ingests, queries, lints, changes.
  raw/             Sources. Read them, never edit them.
  wiki/            Pages maintained by the agent.
    overview.md
    open-questions.md
    concepts/        One page per idea or mechanism.
    schemes/         One page per KEM or family.
    implementation/  Pages about the Go code.
    sources/         One summary page per raw source.
```

The Go code and `testdata/vectors.json` are ground truth. A document that
disagrees with them is wrong, unless the code has a bug, in which case fix
the code.

## The wiki

The docs follow the "LLM wiki" pattern: raw sources that never change, a
wiki of pages the agent maintains, and this schema.

Every wiki page starts with YAML frontmatter:

```yaml
---
title: Short title
type: overview | concept | scheme | implementation | source | questions
updated: YYYY-MM-DD
sources: [paths relative to the repo root]
---
```

Pages link to each other with relative markdown links, so they render on
GitHub and in Obsidian alike. Every page has at least one inbound link, and
`docs/index.md` lists all of them. Keep a page to one subject.

Numbers are copied from tool output or from a source, never retyped from
memory. Each claim says how it is known: stated in a source, tested,
measured, or argued in prose. If something was not run, say so. Nothing
about this scheme's security is proven; no page may suggest otherwise.

Prose is plain and direct. No em dashes. Paragraphs over bullet lists, and
tables for anything with more than two columns of facts.

**Ingest.** A new source lands in `docs/raw/` under a dated name. Read it,
write a summary page in `docs/wiki/sources/`, update every concept and
scheme page it touches, flag any claim it contradicts, update
`docs/index.md`, and append to `docs/log.md`.

**Query.** Read `docs/index.md`, then the pages it points to, then the raw
sources and code where a page is not enough. If the answer is something a
future reader would want, file it as a page or a section and log it.

**Lint.** Check for contradictions between pages, claims the code has made
stale, pages with no inbound link, concepts mentioned without a page, and
broken links. Run `make check` and `make sizes`, since pages quote their
output. Log the pass.

Log entries use this heading so they can be grepped:

```text
## [YYYY-MM-DD] ingest | Title
```

with `ingest`, `query`, `lint` or `change` as the kind.

## Code rules

Comments are complete sentences ending with a period. Every exported
identifier has a doc comment, and every file's package or type comments
explain why the boundary exists.

The root package must not import a concrete KEM or branch on which scheme
is in use. Scheme-specific code lives in `kem/`.

A change to bytes on the wire changes the spec, the code and the vectors
together. `make vectors` is run on purpose, never to make a test pass.

A check that rejects input has a test that fails when the check is removed.

`make check` passes before anything is called done.

When a change alters a fact a document states (a size, a coverage figure,
what is or is not implemented), update the affected pages and the log in
the same change.

No AI tool names or attribution in commits, pull requests or documents.
