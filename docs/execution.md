# Execution

How work gets done in this repository when an agent is driving it: how a
body of work is planned and split, what has to be true before anything is
called done, and what has already gone wrong. It is the operational layer
between `AGENTS.md` (the rules) and `docs/next.md` (the state).

The shape is adopted from the execution system in `roasbeef/loom`. Rules
are added here when something costs real time, with the incident that
earned them.

## 1. The documents and when to touch them

| Document | Role | Update when |
|---|---|---|
| `docs/next.md` | The handoff: where the tree is, rulings made, what is open, what is next with exit criteria. | Rewritten at the end of every body of work. Re-baselined against the tree, never appended to. |
| `docs/notebook.md` | Dated lab notebook: what was believed, what was measured, what changed. | Appended as work happens. |
| `docs/adr/` | Decisions whose consequences outlive the change. | A decision is made or revisited. Amend by addendum. |
| `docs/spec/` | The normative text. | Any change to bytes on the wire, in the same change as the code. |
| `docs/architecture.md` | The code as it is. | A component, flow or owner changes. |
| `docs/index.md`, `docs/log.md`, `docs/wiki/` | The knowledge base. | A source is ingested, a question is answered, or a fact a page states changes. |

Read `docs/next.md` before planning anything.

## 2. Shape of a body of work

One orchestrator plans, verifies and commits. Sub-agents each own one slice
on a disjoint set of files and perform no git operations.

Delegate: a read-only survey, a documentation slice with a clear file list,
an independent review. Do not delegate: the choice of slices, the wire
format, the final verification, or commit messages.

A brief carries the required reading, the files the slice owns and the
files it must not touch, a cut list of what not to build, and the standard
of proof. If a decision is already made, the brief states the decision and
its reason, not the question.

Code and spec are one slice. A change to the wire format that lands in one
and not the other is the failure this repository is most exposed to.

## 3. Verification

A change is done when all of these hold, checked by the orchestrator on the
real tree and not taken from a report.

1. `make check` exits zero. Read the exit status of `make` itself, not of
   the last command in a pipeline: `go test ./... | tail` reports the
   status of `tail`.
2. If bytes on the wire changed: the spec says so, `make vectors` was run
   deliberately, and the diff of `testdata/vectors.json` is the change that
   was intended. A vector diff nobody intended is a regression.
3. If a number in a document changed: it was copied from tool output
   (`make sizes`, `go test -cover`), not typed.
4. If `Process` or a parser changed: `make fuzz`.
5. A new claim about what the code rejects has a test that fails when the
   check is removed. Try the mutation.

The standard of proof for a test is that it fails when the property it
names is broken. Coverage is a floor, not evidence.

Before a substantive change is called done, one independent adversarial
review reads the diff with fresh context. Each finding is checked against
the code before anything is changed for it. A finding about a path no real
input reaches is dismissed with the reason, not patched.

## 4. Landing

Commits are atomic by concern: the code, its tests, the vectors, the docs.
Generated files (`testdata/vectors.json`) get their own commit. Messages
explain why. No tool attribution in commits or pull requests.

Nothing is committed or pushed without the owner asking.

## 5. Hazards

- **This directory sat inside an unrelated git repository.** The parent
  directory is a repository with no commits that holds every sibling
  project as untracked files. `git init` was run here on 2026-12-05 so that
  git commands act on this project alone. Before any git command, check
  `git rev-parse --show-toplevel`.
- **eprint.iacr.org refuses automated fetches.** PDFs return 403 to
  scripted clients and to the in-app browser. The papers in `docs/raw/` were
  supplied by the owner as files. Ask for the file; do not spend time on
  the fetch.
- **A test that samples a large ciphertext at a fixed stride can miss a
  field.** The tampering tests step through packets instead of flipping
  every bit, for speed. When a format grows a field, check the stride still
  lands in it.
- **BigSize boundaries move test expectations.** A length below 253 takes
  one byte and above it three. `TestMalformedFrames` once asserted an
  overflow that did not occur because the payload was short enough for the
  one-byte form. Pick sizes on one side of the boundary and say which.
- **`require.Equal` distinguishes nil from empty slices.** An empty payload
  comes back as an empty, non-nil slice. Compare payloads with
  `bytes.Equal`.
- **A vector copied from a spec may bundle fields.** The BOLT 4 failure
  vector's "failure message" line is the message, the pad length and the
  padding concatenated. Feeding it in whole as the message cost a debugging
  round on 2026-12-05. Decode a copied field against the layout before
  writing the test, and store the parts separately in the fixture.
- **An exported function's checks need a direct test.** `Process` repeats
  the version and size checks of `DecodePacket`, and every test reached it
  through `DecodePacket`, so removing the checks from `Process` broke
  nothing. A hand mutation pass found it. After adding a rejecting check,
  delete it and confirm a test fails.
- **A saved PDF can be read page by page when text extraction fails.** The
  fetch of the Sphinx paper returned raw bytes and no text, and the first
  report said the paper could not be read. Opening the saved file by page
  range worked.
- **The secp384k1 dependency is pinned to a commit, not a tag.** It has no
  releases. Updating it is a deliberate `go get` at a named commit.

## 6. A body of work, end to end

1. Read `docs/next.md`. Pick the item. Write down its exit criterion.
2. Split into slices on disjoint files, or decide it is one slice.
3. Do the work. Append to `docs/notebook.md` as beliefs change.
4. Run the gates in section 3 yourself.
5. Run one independent review. Verify each finding.
6. Update the spec, architecture, ADRs and wiki that the change touched,
   and add a `docs/log.md` entry.
7. Rewrite `docs/next.md`.
