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
  The finneycurves dependency, added on 2026-12-09 for secp512k1, is
  pinned the same way.
- **`-race` together with `-cover` on the lattice code exceeds the test
  timeout.** `make check` once ran `go test -race -count=1 -cover ./...`.
  After the rank-generic ML-KEM and the Kaiburr sets landed, the `kem`
  tests under both flags passed the ten-minute limit, and the gate timed out
  twice on 2026-12-05 before the cause was found. Each flag alone takes
  seconds. The Makefile's test step is now two commands, `go test -race
  -count=1 ./...` and then `go test -count=1 -cover ./...`. If a gate
  times out, run the two flags separately before suspecting a hang.

## 6. A body of work, end to end

1. Read `docs/next.md`. Pick the item. Write down its exit criterion.
2. Split into slices on disjoint files, or decide it is one slice.
3. Do the work. Append to `docs/notebook.md` as beliefs change.
4. Run the gates in section 3 yourself.
5. Run one independent review. Verify each finding.
6. Update the spec, architecture, ADRs and wiki that the change touched,
   and add a `docs/log.md` entry.
7. Rewrite `docs/next.md`.

## 7. Proof tools on the development machine

Installed 2026-12-05. Each was run once on a trivial input to confirm that
it accepts a true statement and, where that is quick to show, rejects a
false one. Lean and ProVerif have since been run on models of this protocol
(`make lean`, `make proverif`); the others have not.

| Tool | Version | How to run it | Checked by |
|---|---|---|---|
| Lean 4 | toolchains 4.24.0 through 4.36.0 under elan, no default set | `lake build` in a project with a `lean-toolchain` file | Not checked here; the Lean model's own build is the check. |
| ProVerif | 2.05 | `opam exec --switch pq-formal -- proverif model.pv` | A secret sent in clear is reported as known to the attacker. |
| Tamarin | 1.12.0, with maude from the same tap | `tamarin-prover --prove model.spthy` | An exists-trace lemma for a leaked fresh value verifies. |
| EasyCrypt | built from the upstream repository's default branch on that date | `opam exec --switch pq-formal -- easycrypt compile file.ec` | Commutativity of integer addition compiles with exit 0; `x = x + 1` exits 1. |
| TLC | 2.19, from `tla2tools.jar` of the TLA+ release v1.7.4 | `/opt/homebrew/opt/openjdk/bin/java -cp ~/.local/share/tlaplus/tla2tools.jar tlc2.TLC Spec` | A four-state counter with an invariant model checks. |

Where things live and why:

- ProVerif and EasyCrypt are in an opam switch named `pq-formal`, created
  for this project so the machine's default OCaml switch is untouched. Use
  `opam exec --switch pq-formal --` or `eval $(opam env --switch=pq-formal)`.
- EasyCrypt's provers are Alt-Ergo 2.4.3 (in the switch) and Z3 5.4.2 (from
  Homebrew), registered by `easycrypt why3config` in
  `~/.config/easycrypt/why3.conf`. Why3 reports that Z3 version, and some
  Alt-Ergo configurations, as not recognized. The smoke test passed anyway.
  If an `smt` call fails where it should not, suspect the prover versions
  before the proof, and pin Z3 to a version in Why3's known list.
- Tamarin comes from the `tamarin-prover/tap` Homebrew tap. Homebrew treats
  that tap as untrusted, and the owner approved trusting exactly three
  formulae from it: `tamarin-prover`, `maude` and `libbuddy`. The tap as a
  whole is not trusted.
- The system Java is version 8, which is too old for current TLA+ tools.
  Homebrew's `openjdk` is installed but not linked into the path, hence the
  full path in the table.
- ProVerif's opam package needs GTK 2 for its interactive viewer, so
  Homebrew's `gtk+` and `expat` were installed for it.
- CryptoVerif is not installed. The plan names it as an alternative to
  EasyCrypt for the combiner proof; install it only if that route is chosen.

Hazard: the first attempt to install ProVerif stopped at an opam prompt
about system packages and reported exit 0 through the shell pipeline. Read
the install log for the line that says the package was installed; do not
trust the exit status of a chained opam command.

Hazards from the first ProVerif model (2026-12-05):

- `secret` and `fail` are reserved words. Using one as a type or function
  name gives a bare "Syntax error" at that position and nothing else.
- A restriction cannot contain a variable of type `time`. Queries can.
- A destructor that lets the adversary wrap a term in a new function symbol
  each time it is applied (a blind XOR of a difference into an encrypted
  field was the case here) makes saturation run without end. So does making
  a key the protocol encrypts under public. A variant that has not finished
  in a few minutes, where its siblings take thirty seconds, is not going to.
- A killed runner can leave `proverif` processes behind, still reading the
  old files. Check with `pgrep -f proverif` before timing anything.
