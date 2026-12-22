# Log

Append-only. Newest entries at the bottom. Entry headings follow
`## [YYYY-MM-DD] kind | Title`, with kind one of `ingest`, `query`, `lint`
or `change`. `grep "^## \[" docs/log.md | tail -5` shows the last five.

## [2026-12-05] ingest | Post Quantum Lightning: Layer by Layer, BOLT 4 section

The owner pasted the onion-layer section of their Delving Bitcoin post. Kept
verbatim in `docs/raw/`. The rest of the post was read through a fetch
summary and is cited as such. Reproduced the max-N size table from the code
(`TestPacketSizesMatchPost`). Flagged two inconsistencies: the "10-20x" text
against the table's range of about 7 to 25 times, and the 65-byte against
132-byte hop sizes used in two of the post's tables.
Pages: sources/delving-pq-lightning, concepts/classical-sphinx-blinding,
concepts/packet-sizes, concepts/packet-format, open-questions.

## [2026-12-05] ingest | Stainton, Post Quantum Sphinx (ePrint 2023/1960)

Read all 19 pages from the copy the owner attached. The PDF could not be
copied into `docs/raw/` (not reachable from the shell, and the ePrint server
refused automated downloads), so a stand-in file records where to get it.
Recorded that the paper's security section and proof appendix are empty.
Pages: sources/stainton-pq-sphinx, concepts/kem-sphinx, concepts/hybrid-kems,
concepts/replay-protection, concepts/security-properties.

## [2026-12-05] ingest | Kaiburr: ML-KEM at (much) higher security (ePrint 2026/2730)

Read pages 1 to 20 of 24 from the copy the owner attached. Same situation
with the PDF as above. Copied parameters, sizes, security estimates, failure
bounds and Coffee Lake cycle counts from the paper's tables. Did not read
pages 21 to 24 (references).
Pages: sources/kaiburr-paper, schemes/kaiburr, schemes/ml-kem,
schemes/hybrids, concepts/packet-sizes.

## [2026-12-05] ingest | The secp384k1 repository

Read the README and Go documentation of `Roasbeef/secp384k1` at commit
`9c16770`. Not copied into `docs/raw/`. Recorded its warnings: no outside
review, variable-time scalar multiplication, not for real keys.
Pages: sources/secp384k1-repo, schemes/dhkem, schemes/hybrids.

## [2026-12-05] ingest | BOLT 4 as lightning-onion implements it

Read `sphinx.go` and parts of `crypto.go`, `packetfiller.go` and
`replaylog.go` in a local checkout of `lightningnetwork/lightning-onion` at
commit `5435509`. Not copied into `docs/raw/`. The BOLT 4 text itself was not
read. Tabulated the differences from this repo.
Pages: sources/bolt4-lightning-onion, concepts/key-schedule, concepts/filler,
concepts/replay-protection.

## [2026-12-05] ingest | Owner direction for the founding session

Recorded the owner's instructions verbatim in `docs/raw/`. One of them gives
an "N/3 speedup" in elliptic-curve discrete logs as the reason for the
secp384k1 hybrids. No source was named. Recorded as stated motivation and
listed as an open question.
Pages: sources/owner-direction, open-questions, schemes/kaiburr,
concepts/kem-interface.

## [2026-12-05] ingest | The LLM wiki gist

Read the gist and saved its text verbatim into `docs/raw/`. Took the wiki's conventions from the owner's
earlier instantiation in the secp384k1 repository.
Pages: sources/llm-wiki-gist.

## [2026-12-05] change | Initial implementation

Added the `kem` package (the `Scheme` interface, three ML-KEM sets through
circl, hashed ElGamal over secp256k1 and secp384k1, three hybrids, and
size-only Kaiburr records), the root `pqsphinx` package (packet construction,
per-hop processing, replay tagging, failure messages), the `onionsize`
command, and three test vectors. `go test -race -count=1 -cover ./...`
passed with 91.6% coverage on the root package and 90.8% on `kem`. A
20-second fuzz run of `FuzzProcess` found nothing. Wrote the wiki from the
code.
Pages: overview, concepts/packet-format, concepts/filler,
concepts/key-schedule, concepts/kem-interface, concepts/failure-messages,
concepts/security-properties, implementation/code-map,
implementation/testing, implementation/test-vectors.

## [2026-12-05] change | Version under the HMAC, parameter floor, BOLT 4 failure vector

Code. The packet HMAC input became
`version || kem_ciphertext || routing_info || assocData`, so a packet cannot
be relabelled as another version at a hop that uses one key for two suites.
This changed bytes on the wire, and `testdata/vectors.json` was regenerated
on purpose. `Params.Validate` now requires `RoutingInfoSize >= 9 + HMACSize`
(41), and `Process` calls `Validate` first, which closed an unsigned
underflow in the frame bounds check for degenerate sizes. `Process` maps
only `kem.ErrCiphertext` to `ErrHMAC` and passes other KEM errors through.
`kem.ErrSeedSize` was renamed `kem.ErrSeed`. In `failure.go`,
`FailureDataSize` became a minimum for message plus padding, messages up to
65,535 bytes are allowed, `DecryptError` accepts any packet of at least 36
bytes, and a hop whose HMAC verifies over an overrunning length field is
returned with `ErrFailureSize`. `cmd/onionsize` prints two ratio columns.

Tests. Added `FuzzFrame`, `TestSmallRoutingInfo`, `TestPaddingIsRandom`,
`TestMalformedFailureIsAttributed` and `TestFailureMatchesBOLT4`, the last
against BOLT 4's "Returning Errors" vector in `testdata/bolt4-failure.json`
(320-byte message, 704 bytes of padding, five hops, attribution data
omitted). `TestTamperingIsDetected` now also covers the last byte, a version
relabel and a wrong-scheme key, `TestVectors` compares the replay tag, and
the `kem` tests reject a 65-byte secp256k1 key.

Measured after the changes: `make check` passed. `go test -race -count=1
-cover ./...` reported 92.4% statement coverage for the root package and
90.8% for `kem`. A 20-second run of each fuzz target found nothing:
`FuzzProcess` 85,599 execs, `FuzzFrame` 890,332 execs. Later the same day
`TestTamperingIsDetected` gained checks that `Process` repeats
`DecodePacket`'s version and length checks on a hand-built packet, and the
same command then reported 93.3% for the root package and 90.8% for `kem`.
The fuzz runs were not repeated after that.

Documents. The specification was updated separately and was the reference
wording. ADR-002 had the version byte added to its HMAC sentence in place,
with a dated addendum saying so. The wiki no longer says the BOLT 4 padding
claim was unchecked, no longer calls 256 bytes an exact failure size, and
no longer says `TestVectors` skips the replay tag. Both Diffie-Hellman KEMs
are now described as not constant time, not only secp384k1. The hybrid
combiner is described as the general split-key PRF form of Giacon, Heuer
and Poettering and not a copy of Stainton's Algorithm 16. The size tables
on concepts/packet-sizes were pasted again from `go run ./cmd/onionsize`.
The two changed diagrams in architecture.md were rendered with `mmdc` to
check that they parse. One claim is from reading the code and has no test:
`Router` does not record a packet that authenticates and then fails to
parse.
The index also gained a line for sources/onion-security-model, a page
from a separate ingest that was not yet listed and was failing `doc-check`.
Pages: architecture, adr/002, README, index, overview, open-questions,
concepts/key-schedule, concepts/packet-format, concepts/kem-sphinx,
concepts/replay-protection, concepts/failure-messages,
concepts/security-properties, concepts/packet-sizes, concepts/filler,
concepts/hybrid-kems, schemes/dhkem, implementation/testing,
implementation/code-map, implementation/test-vectors,
sources/bolt4-lightning-onion, sources/stainton-pq-sphinx.

## [2026-12-05] ingest | The onion-routing security model

Sources: Danezis and Goldberg, "Sphinx" (IEEE S&P 2009), read in full for
sections 2 to 4; Kuhn, Beck and Strufe (IEEE S&P 2020), read as arXiv v1
through its main body; Kuhn, Hofheinz, Rupp and Strufe (ASIACRYPT 2021),
abstract only. Camenisch and Lysyanskaya (CRYPTO 2005) was not read. The
raw note raw/2026-12-05-onion-security-model-papers records this.

Wrote sources/onion-security-model. Added the section "The security model
this has to meet" to formal/plan, with two new properties (P11 bounded
path, P12 wrap resistance), layer unlinkability and tail
indistinguishability as the targets of the unlinkability step, and a table
of what the symbolic models must contain. Everything in that section about
this format is argued, not proven.

The section was read once by an independent reviewer, who found two errors,
both corrected. Wrap resistance does not hold against someone who knows the
producing hop's secret, because a hop's payload is consumed and not
forwarded. And an HMAC that skips the ciphertext is not a broken variant a
symbolic tool would find an attack on, since the KEM already binds the
ciphertext; the sanity variants are now an HMAC that skips the routing info
or the associated data.

## [2026-12-05] change | Re-verify follow-ups

The reviewer confirmed the earlier findings closed. Follow-ups applied:
`kem.Scheme.Decapsulate` now documents that every ciphertext-dependent
failure must wrap `ErrCiphertext`; `EncryptError` documents that messages
over 256 bytes get no padding; the `Packet.HMAC` comment names the version;
the unreachable length guard in `secp256k1Group.dh` was removed, since both
callers check the length; `TestRouterRejectsReplay` now asserts that a
packet which authenticates and fails to parse is not recorded, which the
previous entry listed as untested. A hand mutation pass over 24 sites left
one survivor, an equivalent mutant in `DecryptError`.

## [2026-12-05] ingest | Search for the "N/3 ecdlog speedup"

The owner asked for a search for the claim behind the secp384k1 hybrids.
Read two secondary pages (postquantum.com, 2026-11-26; Symbolic Software,
2026-12-02); the three papers they discuss were not opened. Found: three
unrefereed late-2026 claims of classical subexponential algorithms for
elliptic-curve discrete logs, each resting on unrefereed results about the
Exponential Time Hypothesis, with every reported crossover against
Pollard's rho at primes of tens of thousands of digits or more. Nothing
found states an `n/3` exponent or says a larger curve buys margin. Wrote
sources/ecdlp-claims-2026 and the raw note; updated open-questions,
schemes/dhkem, index and next. The reading of "N/3" as a `2^(n/3)` cost,
under which a 384-bit curve gives 128 bits, is this wiki's inference and is
marked as such.

The owner then supplied the source: a blog post by John D. Cook of the same
date reporting a rumor that an N-bit curve gives N/3 bits of security. It
confirms the reading above and names no paper or algorithm. The source
page, open-questions, schemes/dhkem, index and next now say that the
motivation is a rumor with a citation, and that the three papers are not
known to be related to it.

## [2026-12-05] change | Proof tools installed, handoff brought current

ProVerif 2.05, Tamarin 1.12.0, EasyCrypt and TLC 2.19 were installed on the
development machine and each run once on a trivial input. execution.md has
a new section 7 with versions, commands, where each lives and what was
checked. next.md gained an "In flight" section (the Lean model on its
branch, the combiner issue), a goose and Perennial spike as a new item
after the Lean model, and the working conventions the owner has set.
formal/plan had its status line corrected. No model of the protocol has
been run in any of these tools.
## [2026-12-05] change | Lean model of the packet algebra

Did step 1 of the formal plan. Added `docs/formal/lean/`, a lake project
with a hand-written model of `generateFiller`, the wrap loop of `NewPacket`
and the forwarding branch of `Process`, over arbitrary keystreams and an
opaque per-hop HMAC. P1 (round trip), P2 (filler) and P3 (parser safety)
are proven with no `sorry`; `#print axioms` lists only `propext`,
`Classical.choice` and `Quot.sound`. The BigSize prefix is abstracted as a
codec law, and the BigSize codec is proven to satisfy it. The model
reproduces every packet of the three routes in `testdata/vectors.json`,
with each hop's HMAC taken from its packet and the padding recovered from
the final hop. Deleting either bounds check in `peel` breaks P3, a
filler offset mutation breaks P2, and corrupting a recorded byte fails the
vector check; all three were tried. Added `make lean` and `make
lean-vectors`, outside `make check`. Updated formal/plan, next, index,
overview, concepts/filler, concepts/security-properties,
implementation/code-map and sources/owner-direction. One finding: P1 needs
the tag of each packet the wrap builds, after the first hop's, to be
nonzero, since a zero `next_hmac` ends the route; the pages now say so. An
independent review found no divergence from the Go; it led to narrowing
that hypothesis from every MAC input to the built packet's tags, and to a
lemma tying `peel`'s bounds check to the Go check under BigSize.

## [2026-12-05] change | Lean model merged to main

The branch `lean-packet-algebra` was fast-forwarded into `main` at
`3922d18` and pushed, after `make lean` and `make check` both exited 0 on
it. Updated next and formal/plan, which still described the branch as
unmerged.

## [2026-12-05] change | ProVerif model of the header

Step 2 of the formal plan. Added `docs/formal/proverif/`: a symbolic model
with one honest hop, origins for routes of one to three hops, and an
adversary holding every other key. ProVerif 2.05 reports the queries for
P4, P5, P8 and P10 true, for a KEM with implicit rejection and one with
explicit rejection, and reports the matching property false on each of four
broken variants. `make proverif` runs all six and compares with
`expected/`. No query found a problem with the format. The first version of
the variant with the routing info outside the HMAC passed, which led to
malleability rules for the stream cipher. Updated formal/plan, next, index,
execution (ProVerif hazards) and the top-level README. An independent
review of the model found nothing wrong in its claims; it led to stating
that the HMAC's coverage of the ciphertext and the version is not tested,
to sanity queries for honest forwarding and for the adversary-chosen
routes, and to a time limit per variant in the runner. Updated the wiki
overview and security-properties pages.

## [2026-12-05] change | Kaiburr implemented in Go

Kaiburr-1792, -4608 and -6144 are now Go schemes, built on a rank-generic
ML-KEM in `kem/lattice.go` with the three sets in `kem/kaiburr.go`. `kem.All`
lists eleven schemes where it listed eight. The generic code equals circl and
`crypto/mlkem` at k = 3 and 4, and the three sets equal the authors'
reference C program for the first 100 iterations of its test program. The
three size-only records in `kem/sizes.go` are gone; the three Kaiburr hybrids
remain sized only. `make check` runs the race and coverage test passes as two
commands, and reported 93.8% in the root package and 95.6% in `kem`. A Lean
library, `PqKaiburr`, proves the field arithmetic, compression, noise
samplers and bit packing equal to their formulas. Nothing about Kaiburr's
security is shown. Updated README, architecture, spec (the size table and
two sentences, no wire text), next, execution (the `-race` with `-cover`
hazard), index, formal/plan (one paragraph on `PqKaiburr`), and the wiki
pages overview, open-questions, schemes/kaiburr, schemes/hybrids,
concepts/kem-interface, concepts/packet-sizes, concepts/security-properties,
implementation/testing, implementation/code-map, sources/kaiburr-paper and
sources/owner-direction.

## [2026-12-05] ingest | Kaiburr reference C implementation

Read `github.com/swechchhaad/kaiburr-c` at commit `21c01b8` and built its
`test_vectors` program for k = 7, 18 and 24. It has no license file, so no
source was copied. The SHA-256 of the first 600 output lines equals that of
the Go output for all three sets; the three hashes are recorded in
`docs/raw/2026-12-05-kaiburr-reference-code.md` and pinned in
`TestKaiburrMatchesReference`. Only 100 of the program's 10,000 iterations
were compared. Added the source page `wiki/sources/kaiburr-reference-code.md`,
resolved the missing repository URL in `wiki/sources/kaiburr-paper.md`, and
updated `docs/index.md`.

## [2026-12-05] change | Review pass on the Kaiburr change

One independent review of the four code commits on `kaiburr-go` reported no
correctness problem, no path from network input to a panic, and no test that
could pass for the wrong reason. Three small findings were applied. A test
constant overflowed `int` on 32-bit targets, so the `kem` tests did not
compile there; `GOOS=linux GOARCH=386 go vet . ./kem/ ./cmd/...` now
passes. The same command on `docs/formal/lean/gen` still fails on an older
constant of the same kind, which is left as it is. The sign
mask in the f(t) sampler was held in the field-element type, which is
documented as always reduced; it is a plain `uint16` now. The `PqKaiburr`
README and one docstring quoted the `packBits` comment as it was before it
was corrected. One suggestion was not taken: dropping two assertions from
`TestKaiburrParameters` that other tests also cover.
Pages: formal/lean/PqKaiburr/README.

## [2026-12-05] change | Handoff re-baselined after the Kaiburr merge

`docs/next.md` now names `main` at `5c653a6` as its baseline, lists the
uncommitted step 3 files as in flight with a warning that none of their
results is verified, and carries a recommended order for what remains:
finish and verify unlinkability, then the route blinding design note, with
benchmarks beside it. The order is marked as a recommendation, since the
owner has not ruled on it. Exit criteria were added to the benchmark and
route blinding items.
Pages: next.

## [2026-12-05] ingest | BOLT 4, Route Blinding section

Read the section first-hand from the bolts repository at commit `c278aa9`,
with the payload requirements that mention `path_key` and the section's
rationale. The points taken are in `docs/raw/`; the text is not copied. The
file has no trampoline text.
Pages: sources/bolt4-lightning-onion.

## [2026-12-05] query | Is route blinding feasible without re-randomizable keys

The owner asked whether route blinding, and trampoline, are feasible given
that an ML-KEM key cannot be re-randomized. Filed as a design note. Answer:
yes for both. For blinded paths the recipient encapsulates to each hop's
node key and derives a fresh key pair for the hop from the shared secret;
three constructions are given, with sizes computed from `make sizes` output
and the `MaxHops` formula. None changes the packet layout. One figure
contradicts a reading of the size tables: Kaiburr-1792 fits 20 hops, but
only 17 on a route ending in a three-hop blinded path. Trampoline uses no
key blinding, so only its size is affected; that part is from memory of the
proposal, with no source read. Nothing is implemented or modelled.
Pages: concepts/route-blinding, open-questions, next, index, and a pointer
from the spec's "Not yet specified" list.

## [2026-12-05] change | Route blinding construction chosen (ADR-005)

The owner chose the delegated key construction from the route blinding
design note, and confirmed blinded paths stay hybrid under a hybrid suite.
Recorded as ADR-005 with what follows from it and what is still open. The
handoff lists it under rulings. Nothing is specified or implemented.
Pages: adr/005, adr/README, concepts/route-blinding, next, index.

## [2026-12-05] change | First benchmark run, and a slowdown after circl

Added `BenchmarkKEM`, `BenchmarkNewPacket` and `BenchmarkProcess`, and
`make bench`. Ran them once on an Intel i9-13900K under Linux, with a
lightning-onion v1.4.0 baseline measured by a separate module that is not a
dependency here. The output is kept verbatim in `docs/raw/`. Two rows of
the first table did not add up: a hop under ML-KEM-768 cost far more than
its decapsulation, and more than a hop under Kaiburr-1792. A throwaway
experiment showed HMAC-SHA256 running about forty times slower after
circl's ML-KEM code and unaffected after the pure Go lattice code. The
cause is inferred and not confirmed. This contradicts what ADR-001 assumed
about circl being the faster backing, so an addendum was added there and
the backing is listed as open in the handoff. No code outside the
benchmarks changed.
Pages: implementation/benchmarks, implementation/testing, adr/001, next,
index.

## [2026-12-05] change | ML-KEM moved to the lattice code (ADR-006)

The three ML-KEM sets no longer run on circl. `kem/mlkem.go` defines them as
`latticeScheme` values, and circl is a test-only reference in
`kem/circl_test.go`. `make check` after the change: 93.8% of statements in
the root package and 95.9% in `kem`. The test count is unchanged at 35 tests
and 2 fuzz targets, plus 3 benchmark functions, counted with grep.
`TestGenericMatchesMLKEM` now checks ML-KEM-512 against circl for the first
time. Not done: a constant-time audit of the lattice code, and a report of
the slowdown to circl.
Pages: README, architecture, index, next, wiki/schemes/ml-kem,
wiki/schemes/kaiburr, wiki/concepts/kem-interface,
wiki/implementation/code-map, wiki/implementation/testing, log.

## [2026-12-05] change | Step 3 of the formal plan: unlinkability

Layer unlinkability and tail indistinguishability as ProVerif equivalences
(eight games, nine protocol and KEM variants), a model with two honest hops,
a KEM that does not bind its ciphertext, and a Tamarin model of the tagging
adversary with XOR. Rerun on 2026-12-05 before committing:
`docs/formal/proverif/run-step3.sh` 77 of 77 ok, `make proverif` six of six
ok, `docs/formal/tamarin/run.sh` two of two ok. No weakness in the format
was found. The limits are listed in the plan's step 3; nothing here is a
proof that the scheme is secure. New make targets: `proverif-step3` and
`tamarin`.
Pages: formal/plan, formal/proverif/README, formal/proverif/unlinkability,
formal/tamarin/README, README, next, index.

## [2026-12-05] query | Does Go's SIMD support speed up the lattice code

Asked by the owner. An AVX2 transform, inverse and multiply-accumulate were
written with `simd/archsimd` in a scratch copy and measured on the benchmark
host: about two thirds of the time for a lattice KEM operation, 7 to 26
percent less for a hop. Not merged: experimental package, amd64 only, the
experiment flag alone slows a hop under DHKEM-secp256k1 from 128.7 to about
280 microseconds, and the vector path is outside the Lean model. The first
version reproduced the slowdown seen under circl, and VZEROUPPER fixed it,
which supports the inferred cause. The code and the output are in
`docs/raw/2026-12-05-simd-experiment.md`.
Pages: implementation/benchmarks, adr/006, next, index.

## [2026-12-07] change | License, and cleanup before the repository went public

The owner chose the MIT license and asked for the repository to be made
public. `LICENSE` was added. The verbatim copy of the LLM wiki gist in
`docs/raw/` was replaced with a pointer to the revision that was read, since
the text is not this project's to redistribute; this is the one exception to
the rule that raw sources are never edited. A scratch directory path in the
diff header of `docs/raw/2026-12-05-simd-experiment.md` was shortened. The
earlier text of both files remains in the git history.
Pages: sources/llm-wiki-gist, index, next, README.

## [2026-12-07] change | NIST P-521 DHKEM and two P-521 hybrids

A proposal for a Bitcoin base-layer cryptography upgrade, posted to Delving
Bitcoin on 2026-12-07, picks P-521 as its curve, so the hybrids gain P-521
as a classical half (ADR-007). New: `kem.DHKEMP521` (`DHKEM-P521`),
`kem.P521MLKEM768` (`DHKEM-P521+ML-KEM-768`) and `kem.P521MLKEM1024`
(`DHKEM-P521+ML-KEM-1024`), all in `kem.All()`. The group runs on the
standard library's `crypto/ecdh` and `crypto/elliptic`, with 67-byte
compressed SEC 1 points and a 66-byte seed whose seven high bits are
cleared. No module dependency was added. `make sizes`: 1,251-byte public
key, 1,155-byte ciphertext and 1,287 bytes per hop for the ML-KEM-768
hybrid, and 1,635, 1,635 and 1,767 for the ML-KEM-1024 one. New tests in
`kem/p521_test.go` include RFC 5903's 521-bit vector; each rejecting check
was deleted by hand and a test failed. `testdata/vectors.json` gained a
fourth route; the first three are byte for byte unchanged. The Lean vector
data was regenerated with `make lean-vectors` and its count guard set to
four. `make check` passed, and `make lean` was run afterwards and passed on
all four routes.
Pages: spec, README, architecture, adr/007, adr/README, formal/lean/README,
schemes/dhkem, schemes/hybrids, concepts/packet-sizes,
concepts/kem-interface, concepts/security-properties, implementation/testing,
implementation/test-vectors, implementation/code-map,
implementation/benchmarks, overview, open-questions, index, next.

## [2026-12-07] change | Correct two stale lines in the handoff

`docs/next.md` still said the P-521 work was uncommitted in the working
tree; it was committed in `a84b82a` and `4c390a4`. It also said `make lean`
had not been run on the vector data that includes the P-521 route, which
contradicted its own statement, and the entry above, that `make lean` passed
on all four routes on 2026-12-07. Both lines are corrected. Nothing was rerun
for this change.

## [2026-12-08] change | The KEM as a Lean structure, and P1 over it

Added `Kem.lean`, `KemPacket.lean` and `KemExample.lean` to the Lean
library. `KEM` is a structure with the ciphertext-size law as a field,
`CorrectKEM` adds perfect correctness, and `hybrid` builds a KEM from two
with the combiner as a parameter. Proven with no `sorry`:
`hybrid_roundTrips`, `hybridCorrect`, `deliverKEM_newPacket` and
`deliverKEM_newPacket_correct`. `#print axioms` reports `propext` for the
two hybrid results and `propext`, `Classical.choice` and `Quot.sound` for
the two packet theorems. `make lean` passed on 2026-12-08. ML-KEM and
Kaiburr are not perfectly correct, so the packet theorem over a plain `KEM`
takes a round-trip hypothesis per hop. Nothing here is about security.

An independent review of the three files found no vacuous theorem and no
mismatch with `kem/hybrid.go`, and four places where the text claimed more
than the theorems give. Applied: the docs now say every Go hybrid is
covered by the conditional form, `KemDH.lean` proves a Diffie-Hellman KEM
over an abstract group is a `CorrectKEM` where the text had only asserted
it, the header of `KemPacket.lean` lists what it leaves out, and
`KemExample.lean` runs `newPacket` and `deliverKEM` by evaluation.

Updated: formal/lean/README, formal/plan (the status header, which still
said step 3 was plan only, and step 4), concepts/hybrid-kems, next, index.
`formal/tamarin/README.md` said no make target ran the model; `make
tamarin` does, and the line is corrected.

## [2026-12-08] change | One page for formal verification across the stack

Added `wiki/formal-verification.md`: one table per repository (pq-sphinx,
pq-lightning-channels, pq-lightning-gossip, pq-bolt-noise) of what is
proven, model checked, analysed symbolically and tested, with limits and
rerun commands. The sibling repositories' numbers were copied from their
own READMEs and handoffs on 2026-12-08 and nothing in them was rerun for
this page. The siblings were private on that date. Linked from the index
and the README.

## [2026-12-08] change | Goose proofs, a wider Lean check, and P9 in EasyCrypt and VCV-io

Four pieces of formal work landed together. The Lean check against the Go
code grew from four routes to a generated corpus: 42 routes and 327 hops, 39
single packets with `Process`'s verdict (30 rejections) and 5 refused
routes, with SHA-256 and HMAC implemented in Lean; no disagreement was
found. A Goose and Perennial project (`make goose`) proves the Go BigSize
codec, `frameSize`, `xorBytes` and `generateFiller` against the Lean model;
`Process` was attempted and reverted, since the generated struct instances
for untranslated types are `sorry`. P9 is machine checked for classical
adversaries in the single-challenge game, in EasyCrypt (`make easycrypt`)
and separately in Lean over VCV-io (`make vcvio`). An independent audit of
the EasyCrypt statements found a losslessness hypothesis the Go
Diffie-Hellman KEM does not meet and an unstated single-challenge scope;
both were fixed. The EasyCrypt lemmas hold for any combiner in which the
secure half's PRF sees the other half's ciphertext. Updated the summary
page, the plan, the handoff, the hybrid KEMs page, the index and the
README. `make check`, `make lean`, `make goose`, `make easycrypt` and `make
vcvio` all exit 0 on the merged tree. The Giacon, Heuer and Poettering
paper could not be fetched and is still not ingested.

## [2026-12-08] change | Second formal round: Process, the failure path, many challenges, one hop, route blinding

Four branches merged into `fv2-round`, each in its own directory. Goose
(`fv2-goose2`) now proves `Process` against the model's `peel` on every
path, under six named contracts, an array equality hypothesis and `hbound`,
and states the `NewPacket` triple without proving it. The Lean library
(`fv2-failure`) models the failure path in `Failure.lean`, proves five
attribution theorems under the named hypothesis `NoTag`, and checks the
model against `DecryptError` on 32 generated cases, BOLT 4's vector among
them. EasyCrypt (`fv2-reduction`) adds `mc_from_single` and the hybrid
multi-challenge lemmas, and `hop_integrity` and `hop_secrecy` for one honest
hop, with hybrid instances and negative controls. ProVerif (`fv2-blinding`)
models construction A of ADR-005 in `formal/proverif/blinding/`, with the
new target `make proverif-blinding`; no query found a problem with the
construction.

Findings recorded in the handoff: `Params.Validate` accepts a
`RoutingInfoSize` near `math.MaxInt64` (issue 11, code not changed);
`DecryptError` never reads the pad length field; the hop lemmas assume HMAC
is a PRF keyed through its message input, unlike the combiner; the
multi-challenge `_delta` forms need lossless encapsulation, which the Go
DHKEM lacks, and the multi-challenge game is not adaptive; a specification
of route blinding should make a node treat a path ciphertext beside the
onion differently from one inside its payload, and the identity hiding
result assumes the introduction node's outgoing link is unobserved.

Updated: the summary page for all four repositories' second round (the
sibling rows copied from their READMEs, not rerun), the plan, the handoff,
the index, the README, the ProVerif README, and the route blinding,
failure messages, hybrid KEMs and security properties pages. ADR-005 gained
a dated addendum that links the model; its decision is unchanged. `make
check`, `make lean` and `make easycrypt` exit 0 on the merged tree. `make
goose`, `make vcvio` and `make proverif-blinding` were not rerun here, since
no merge touched their files in a conflicting way.

## [2026-12-09] lint | After the two formal verification rounds

One pass over every page against the tree at `main` (`ec26be5`), the READMEs
under `docs/formal/`, the open issues in the tracker, and the three sibling
repositories' formal READMEs, read only. `make check` passed before and after.
`make sizes` was not run, since no page's size figures were touched, and none
of the slow formal gates was run.

Fixed: `open-questions.md` said the route blinding construction was left to
the owner, though ADR-005 chose construction A; it now says what ADR-005
decided, that the ProVerif model exists, and what stays open. It gained
entries for the combiner (issue 1) and for `Params.Validate` (issue 11), the
only two open issues. `security-properties.md` opened with "As of 2026-12-05
only correctness has a proof"; the intro now lists the Lean, Goose, ProVerif
and EasyCrypt results with their scope. Its "Link unlinkability" and
"Route-length hiding" rows said "Argued"; they now say that layer
unlinkability and tail indistinguishability are ProVerif equivalences over
ideal primitives on routes of two and three hops with one honest hop, and
list what the models leave out (frame lengths, XOR inside the games, more than
three hops, a computational bound, timing). `overview.md` and the intro of
`route-blinding.md` no longer say that nothing about blinding is modelled.
`plan.md` and `next.md` no longer say "Nothing has been tried" about Goose
without the date and the result, and the plan's remark that the unlinkability
claim is an argument until the oracle model goes through now points at step 3.
`next.md` has a new baseline, drops the claim that the failure path is outside
all models, and calls the unresolved TI results by their number (the three
HMAC variants). `filler.md` and `security-properties.md` said three vectors
where `testdata/vectors.json` has four routes. `formal-verification.md` no
longer says the sibling second rounds sit on local branches; they merged. The
README's check list gained `make proverif-blinding`.

Found and left alone: the spec was not touched. The `unlinkability.md` and
`proverif/README.md` pages were not edited, since they match their expected
files.

## [2026-12-09] change | Params.Validate bounds the routing info size

`Params.Validate` gained one case, before the packet size sum: a
`RoutingInfoSize` above `MaxPacketSize` is refused. Without it a size near
`math.MaxInt64` made the sum wrap negative and `Validate` returned nil
(issue 11). `TestParamsValidate` gained three sizes; it was run before the
fix and failed on `math.MaxInt64 - 40`, as the issue reports. No bytes on the
wire change and the vectors were not regenerated. The Goose proof was not
touched and still assumes `hbound`; `formal/goose/README.md`, `formal/plan.md`,
`next.md`, `wiki/formal-verification.md` and `wiki/open-questions.md` now say
that the code is fixed and the hypothesis remains. `make goose` was not rerun.

## [2026-12-09] change | secp512k1 DHKEM and two hybrids

`kem.DHKEMSecp512k1` (`DHKEM-secp512k1`), `Secp512k1MLKEM768` and
`Secp512k1MLKEM1024` were added, on the `secp512k1` package of
`github.com/roasbeef/finneycurves` at commit `41a059d`, at the owner's
request (ADR-008). `kem.All()` now lists seventeen schemes. Pages updated:
the spec (seed sizes, encoding table, a secp512k1 paragraph, label names,
both size tables, side channels, a reference), `README.md`, `architecture.md`,
`next.md`, `index.md`, `adr/README.md`, the new ADR-008, and the wiki pages
`overview`, `packet-sizes`, `dhkem`, `hybrids`, `code-map`, `testing`,
`kem-interface` and `security-properties`. Size rows are copied from
`make sizes`. The scheme counts were checked against `kem.All()`, which the
end-to-end and wire-size tests iterate. Not run: `make vectors` (no vector
exists for the new schemes), any benchmark, and `make goose` (the Goose
snapshot was not regenerated). The group has no known-answer test against an
outside source. `wiki/formal-verification.md`'s count of 14 schemes is about
pq-bolt-noise and was left alone.

## [2026-12-09] change | Construction and processing diagrams on the KEM Sphinx page

Added two Mermaid flowcharts to `wiki/concepts/kem-sphinx.md`: packet
construction at the origin node and processing at a hop, each with the
hybrid KEM step drawn out. They follow the spec's "Packet construction" and
"Onion decryption" sections and include the replay check, which the
code-level diagrams in `architecture.md` do not. Both were rendered with the
Mermaid command-line tool to check that they parse. No code or wire format
changed.

## [2026-12-21] change | The onion key is not the transport key

The owner ruled that a node's onion key and its transport key are separate
key pairs (pq-bolt-noise ADR-004). The open question "one KEM key or two" is
replaced by the one the ruling leaves: how the onion key rotates, and what
that does to blinded paths. The security properties page and the handoff
follow. No code changes.
