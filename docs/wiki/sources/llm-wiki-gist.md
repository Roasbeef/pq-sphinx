---
title: "Source: the LLM wiki gist"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-llm-wiki-gist.md]
---

# Source: the LLM wiki gist

Andrej Karpathy's `llm-wiki.md`, a short "idea file" describing a pattern for
knowledge bases that a language model builds and maintains. The owner named
it as the model for this wiki. `docs/raw/` holds a pointer to the revision
that was read on 2026-12-05.

## The pattern

The gist contrasts two ways of using documents with a model. In retrieval,
the model searches raw documents at question time and re-derives whatever
synthesis the question needs, every time. In the wiki pattern, the model
reads each source once and folds it into a persistent set of interlinked
markdown pages, which it then keeps current. Knowledge accumulates in the
pages instead of being rebuilt per query.

It describes three layers. Raw sources are immutable and are the ground
truth. The wiki is the model's to write and maintain. A schema file tells the
model the conventions and workflows.

It describes three operations. Ingest reads a new source and updates every
page it touches. Query answers a question from the wiki and files a good
answer back as a page. Lint checks the wiki for contradictions, stale claims,
orphan pages and missing links.

Two files help navigation: an index that catalogs every page with a one-line
summary, and an append-only log with a greppable heading format.

The gist says it is deliberately abstract and that each project should work
out its own structure.

## How this repo instantiates it

The instantiation follows the owner's earlier one in the
[secp384k1 repository](secp384k1-repo.md), whose `AGENTS.md` was read as the
template.

| Layer or file | Here |
|---|---|
| Raw sources | `docs/raw/`, files prefixed with the date they were added |
| Wiki | `docs/wiki/`, in `concepts/`, `schemes/`, `implementation/` and `sources/` |
| Schema | `AGENTS.md` at the repo root |
| Index | [docs/index.md](../../index.md) |
| Log | [docs/log.md](../../log.md) |

Conventions taken from that template: YAML frontmatter with title, type,
updated date and sources on every page. Relative markdown links. One subject
per page. Every page reachable from the index and from at least one other
page. Each claim says how it is known. Numbers copied from tool output or
from a source, not from memory.

## One addition

The gist's ground truth is the raw sources. Here the Go code is ground truth
too, as it is in the secp384k1 repository: a page that disagrees with the
code is wrong. Pages cite the files they describe in their frontmatter.
