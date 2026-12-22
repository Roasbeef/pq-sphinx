# Current handoff

Written 2026-12-05 against `main` at `8772a50`, brought current on
2026-12-07 against `main` at `cdd1ecc` (the P-521 work landed after that, in
`a84b82a` and `4c390a4`), and linted on 2026-12-09 against `main` at
`ec26be5`, the merge of the second formal round (pull requests 8 and 14).
`git status` is the check, do not assume. On 2026-12-09 `make check` passed
and gave the coverage figures below, and the document links, the counts of
schemes, decision records and test vector routes, and the make targets were
compared with the tree. The formal claims come from the READMEs under
`docs/formal/` and were not rerun, since none of the slow formal gates was
run in that pass. The remaining claims were last checked on 2026-12-05 or
2026-12-07. Re-baseline them, do not carry them forward. The formal work of
2026-12-08, in two rounds, is recorded below.

## Where it is

The KEM Sphinx packet format works end to end in Go for seventeen schemes:
ML-KEM-512, 768 and 1024, Kaiburr-1792, -4608 and -6144, hashed-ElGamal
DHKEMs over secp256k1, secp384k1, secp512k1 and NIST P-521, and seven hybrids. The
P-521 DHKEM and its two hybrids, `DHKEM-P521+ML-KEM-768` and
`DHKEM-P521+ML-KEM-1024`, were added on 2026-12-07 (ADR-007), because a
Bitcoin base-layer upgrade proposal picks P-521 as its curve. The secp512k1
DHKEM and its two hybrids, `DHKEM-secp512k1+ML-KEM-768` and
`DHKEM-secp512k1+ML-KEM-1024`, were added on 2026-12-09 at the owner's
request (ADR-008), on `github.com/roasbeef/finneycurves` at commit
`41a059d`. A packet is built by
`NewPacket`, peeled by `Process` at each hop, and a failure message makes the return trip through
`EncryptError`, `WrapError` and `DecryptError`.

`make check` passes: gofmt, vet, `go test -race -count=1 ./...` and then
`go test -count=1 -cover ./...` (93.8% of statements in the root package,
95.6% in `kem` on 2026-12-09), and the doc link check. The two test commands are separate
because the race detector with coverage counters exceeded the ten-minute
timeout on the lattice tests; see [execution.md](execution.md).
Twenty-second runs of `FuzzProcess` and `FuzzFrame` found nothing.

An independent review of the code and spec was done once and its findings
applied; the notebook entry "review pass" lists them. A hand mutation pass
over 24 sites (HMAC inputs, filler, frame bounds, parameter floor, replay,
failure path, combiner, KDF) left one survivor, which is an equivalent
mutant in `DecryptError`.

The failure path reproduces BOLT 4's own "Returning Errors" vector
(`testdata/bolt4-failure.json`). That is the only part of the code checked
against an implementation-independent source.

Step 1 of the formal plan is done: a hand-written Lean 4
model of the packet algebra, with P1 (round trip), P2 (filler) and P3
(parser safety) proven. The model is checked against the Go code on 42
routes and 327 hops, 39 single packets with `Process`'s verdict and 5 routes
`NewPacket` refuses, with each HMAC computed in Lean; the keystream and the
shared secrets are still supplied by the Go side. Since 2026-12-08 the library also has the KEM as a
structure with laws (`Kem.lean`, `KemPacket.lean`): P1 is proven from
encapsulation to decapsulation over any KEM whose encapsulations round
trip, and the hybrid of two perfectly correct KEMs is proven perfectly
correct for any combiner. A Diffie-Hellman KEM over an abstract group is
proven perfectly correct (`KemDH.lean`). ML-KEM and Kaiburr are specified
with a nonzero failure rate, so they and every hybrid in `kem.All()` get
the conditional form. `make lean` builds it; `make check` does not, since it needs
`elan`. These are functional properties. Nothing about the scheme's
security is proven. See [formal/lean/README.md](formal/lean/README.md).

Three more projects landed on 2026-12-08, each with its own make target
that `make check` does not run. [formal/goose/](formal/goose/README.md)
(`make goose`) proves the Go BigSize codec, `frameSize`, `xorBytes` and
`generateFiller` against the Lean model with Goose and Perennial. The codec
has no hypotheses beyond the package's proved initialized state, and
`generateFiller` holds under two named contracts, for `deriveKey` and
`keystream`. In the second round `Process` was proved against the model's
`peel` on every path (`wpProcess`), under six contracts (key derivation,
the stateful stream, the packet HMAC, `hmac.Equal`, the `kem.Scheme`
methods, `Params.Validate`), a hypothesis that `==` on `[32]byte` is
equality, and `hbound`, that the routing info plus the ciphertext is below
`2^62`. A proved triple excludes a panic, so under those hypotheses
`Process` reads and writes no slice out of bounds. `NewPacketSpec` states
the `NewPacket` triple and is not proved. [formal/easycrypt/](formal/easycrypt/README.md) (`make
easycrypt`) and [formal/vcvio/](formal/vcvio/README.md) (`make vcvio`)
each prove P9 for classical adversaries in the single-challenge game: the
hybrid is IND-CCA if either half is, given that HMAC keyed by that half's
secret is a PRF. The VCV-io project needs Mathlib, about 7.6 GB under
`.lake`. In the second round EasyCrypt added `mc_from_single`, which
carries any KEM's single-challenge IND-CCA advantage to `q` challenges
under one key at a factor of `q`, with the hybrid instances
`hybrid_mc_first`, `hybrid_mc_second` and their `_delta` forms, and a model
of one hop with one honest packet, in which `hop_integrity` and
`hop_secrecy` bound integrity and payload secrecy by the KEM, key
derivation, MAC and stream advantages. `make easycrypt` checked all nine
files in 17.57 seconds on the merged tree. Open on P9: the adaptive multi-challenge game, a
multi-user notion, the Diffie-Hellman KEM's own IND-CCA security, and
quantum adversaries.

The failure path is modelled in Lean (`Failure.lean`): five theorems give
the round trip at any position and what a corrupting hop can make the
origin conclude, under the named hypothesis `NoTag` that no hop closer to
the origin finds its own valid HMAC. The model agrees with `DecryptError`
on 32 generated cases, BOLT 4's vector among them. `make lean` builds it.
See [the failure message](formal/lean/README.md#the-failure-message).

Route blinding by a delegated key (ADR-005, construction A) is modelled in
ProVerif in [formal/proverif/blinding/](formal/proverif/blinding/README.md)
(`make proverif-blinding`, 13 jobs, 455 seconds when its author ran it).
Payload secrecy, delegated key secrecy, integrity of the encrypted
recipient data and identity hiding of the blinded hop come out true under
both KEM libraries; a recipient can read the layers of its own path's hops;
three broken derivations and the leaky KEM fail where they should. It
found no problem with construction A.

Step 2 is done too: a ProVerif model of the header as a protocol, in which
integrity (P4), payload secrecy (P5), replay safety (P8) and failure
attribution (P10) all come out true for one honest hop on routes of one to
three hops, and four deliberately broken variants each fail the property
they should. `make proverif` runs it in about two minutes; `make check`
does not, since it needs ProVerif. The primitives are ideal and messages
are terms, so this is evidence about the protocol's logic and not a
security proof. It found no problem with the format. See
[formal/proverif/README.md](formal/proverif/README.md).

Kaiburr is implemented: `kem/lattice.go` is ML-KEM with the rank, the noise
sampler and the compression widths as parameters, and `kem/kaiburr.go`
defines `Kaiburr1792`, `Kaiburr4608` and `Kaiburr6144` on it. Since ADR-006,
`kem/mlkem.go` defines the three ML-KEM sets on the same code, so it carries
all six lattice schemes. It is checked in two ways. At k = 2, 3 and 4 with
ML-KEM's noise and compression, which are the exported ML-KEM sets, the code
equals circl (50 seeds each) and, at k = 3 and 4, `crypto/mlkem` (10 seeds
each).
At k = 7, 18 and 24 the SHA-256 of the first 100 iterations of output equals
that of the authors' reference C program, built from
`swechchhaad/kaiburr-c` at commit `21c01b8`; the authors publish no
known-answer files. See [wiki/schemes/kaiburr.md](wiki/schemes/kaiburr.md).
The three Kaiburr hybrids are still sized only, since they are not in
`kem.All()`.

A second Lean library, `PqKaiburr`, models the field arithmetic,
compression, noise samplers and bit packing of `kem/lattice.go` and proves
them equal to their formulas. The inverse NTT and ring multiplication are not
proven, the model is hand-transcribed, and the properties are functional and
not about security. `make lean` builds it. See
[formal/lean/PqKaiburr/README.md](formal/lean/PqKaiburr/README.md).

Step 3 is done as well: layer unlinkability (five games) and tail
indistinguishability (three games) are stated as ProVerif `choice`
equivalences, on routes of two and three hops with one honest hop, and all
come out true for the format as specified under the implicit, explicit and
malleable KEM models. The broken variants fail where they should (zero
padding fails TI, an HMAC without the routing info, associated data or
ciphertext fails LU, no replay log fails both, a leaky KEM fails all). A
Tamarin model of the tagging attack with XOR falsifies `blind_flip` as
specified and verifies it with the routing info in the HMAC. `make
proverif-step3` and `make tamarin` rerun it. It found no weakness in the
format and is not a security proof; the limits are in
[formal/proverif/unlinkability.md](formal/proverif/unlinkability.md).

ProVerif was not extended for Kaiburr. Kaiburr is an implicit-rejection KEM,
the case `kem-implicit.pvl` covers, and the symbolic model treats every KEM
as ideal, so it says nothing about Kaiburr itself.

What exists beyond the code:

- [spec/pq-onion-routing.md](spec/pq-onion-routing.md): draft 0 of the
  BOLT 4 replacement text.
- [architecture.md](architecture.md): components, construction, processing,
  failure path, with rendered diagrams.
- [formal/plan.md](formal/plan.md): which properties to prove with which
  tool, and the security model the proofs have to be stated against (the
  Sphinx paper's four properties, the 2020 corrections to them, and where
  this format differs). Steps 1 to 3 done, the rest plan only.
- [formal/lean/](formal/lean/README.md): the Lean model, its proofs, and
  its check against the vectors.
- [formal/proverif/](formal/proverif/README.md): the ProVerif model, its
  queries, and the expected results `make proverif` checks against.
- [formal/tamarin/](formal/tamarin/README.md): the tagging model with XOR.
- [formal/goose/](formal/goose/README.md) (`make goose`),
  [formal/easycrypt/](formal/easycrypt/README.md) (`make easycrypt`),
  [formal/vcvio/](formal/vcvio/README.md) (`make vcvio`) and
  [formal/proverif/blinding/](formal/proverif/blinding/README.md) (`make
  proverif-blinding`): the program proofs, the game-based proofs and the
  route blinding model. None of these targets is part of `make check`.
- [adr/](adr/README.md): eight decisions.
- [index.md](index.md) and `wiki/`: the knowledge base, maintained under the
  rules in `AGENTS.md`.
- `testdata/vectors.json`: four complete routes. Regenerated on
  2026-12-05 when the version byte was added to the HMAC input, and on
  2026-12-07 to append a DHKEM-P521+ML-KEM-768 route; the first three
  routes were byte for byte unchanged by the second. The Lean vector data
  was regenerated to match and its count guard set to four, and `make lean`
  passed on all four routes on 2026-12-07.

## Rulings already made

Do not re-litigate these without new information. Each has an ADR.

- The KEM is a parameter; the packet code names no scheme (ADR-001).
- ML-KEM runs on the generic lattice code in `kem/lattice.go`, checked
  against circl (a test-only dependency) and `crypto/mlkem` (ADR-006, which
  supersedes the circl backing of ADR-001). Decided on 2026-12-05 on the
  benchmark numbers.
- The next hop's ciphertext is a fixed field in the frame, and the final
  frame omits it (ADR-002).
- BOLT 4's ciphers, labels and failure scheme are unchanged; there is no
  SPRP payload (ADR-003).
- Hybrids use the split-key PRF combiner (ADR-004).
- P-521 is a third classical half, on the standard library's `crypto/ecdh`,
  with 67-byte compressed points and a 66-byte seed whose seven high bits
  are cleared (ADR-007).
- secp512k1 is a fourth classical half, experimental like secp384k1, with
  64-byte x-only points and a 64-byte seed read directly as the scalar
  (ADR-008). Its nickname in the finneycurves repository is Finney-512; the
  code and docs use the systematic name.
- Route blinding gives each blinded hop a KEM key pair derived from a
  ciphertext to its node key, and stays hybrid under a hybrid suite
  (ADR-005). A direction, not yet spec text or code.
- One suite per packet. Mixed-scheme routes are out.
- The packet HMAC covers the version byte, and a KEM key serves one suite
  only (spec, KEM requirements and Integrity).
- The proof targets for anonymity are layer unlinkability and tail
  indistinguishability, not the original four properties (formal plan).
- The SIMD vector code for the lattice arithmetic is not merged. The
  package is experimental and amd64 only, `GOEXPERIMENT=simd` slows
  unrelated code on the benchmark host, and the code is outside the Lean
  model. It is kept in `docs/raw/2026-12-05-simd-experiment.md`. The owner
  may overrule this.

## Deliberately left open

These are the owner's calls. Nothing in the code presumes an answer.

- **Which suite is mandatory, and its `max_hops`.** The spec lists
  candidates and assigns no version byte. The tests use version 1.
- **How the onion key rotates.** It is separate from the transport key (the
  owner's ruling of 2026-12-21, pq-bolt-noise ADR-004). How long a hop keeps
  an old key is open, and dropping one ends every blinded path made to it.
- **The secp384k1 rationale.** The owner's note says a speedup in finding
  elliptic curve discrete logs motivates the larger curve and keeps hybrids
  worthwhile. The source is a rumor, reported on 2026-12-05, that an N-bit
  curve gives N/3 bits of security; see
  [wiki/sources/ecdlp-claims-2026.md](wiki/sources/ecdlp-claims-2026.md).
  Whether the rumored result exists is open, and the secp384k1 hybrids
  stand as a hedge until it is settled.
- **The combiner.** Split-key PRF, as in Stainton's paper, or a single-hash
  combiner. The mechanized proofs use no random oracle, so for this combiner
  the question is whether HMAC-SHA256 is a PRF against a quantum adversary
  making classical queries. Tracked in
  <https://github.com/Roasbeef/pq-sphinx/issues/1>.
- **Two details of route blinding.** The owner chose the delegated key
  (ADR-005). Still open: whether a cheaper second mechanism for paths given
  to one payer is worth specifying, and whether a node holds a separate key
  for path ciphertexts.

- **Whether to merge the SIMD code** behind its build tag, given the
  numbers in [benchmarks](wiki/implementation/benchmarks.md).
- **Reporting the circl slowdown upstream.** Outward-facing, so the owner's
  go-ahead is needed first. Nobody has checked whether it is known.
- **The duplicate stdlib block in `TestGenericMatchesMLKEM`**, which
  `TestMLKEMMatchesStdlib` now covers. Removing a test is the owner's call.

## Open from the second formal round

Found or stated by the work merged on 2026-12-08. None of it changed code.

- **`Params.Validate` accepts a `RoutingInfoSize` near `math.MaxInt64`**
  ([issue 11](https://github.com/Roasbeef/pq-sphinx/issues/11)). The packet
  size sum wraps negative in Go `int` arithmetic and the check passes; a
  scratch test measured `PacketSize()` at -9223372036854775048 with
  `Validate()` returning nil. `Process` then rejects every packet at its
  size check, and `NewPacket` would call `make` with that size. The
  parameters come from the caller, not the wire. The Goose proof of
  `Process` carries the hypothesis `hbound` because of it. Fixed in the Go
  code on 2026-12-09: `Validate` rejects a `RoutingInfoSize` above
  `MaxPacketSize` before the sum, with a test. The proof still assumes
  `hbound`, since `Validate` is not translated.
- **`DecryptError` never reads the pad length field.** A failure body whose
  `pad_len` claims more padding than follows is accepted, in the Lean model
  and in Go by the generated cases. Whether that should be checked is open.
- **The EasyCrypt assumptions differ between results.** The hop lemmas take
  the key derivation, `HMAC(key = label, message = ss)`, as a PRF keyed
  through its message input, which is a different assumption from the
  combiner's HMAC keyed through its key input. The `_delta` forms of the
  multi-challenge lemmas need both encapsulation distributions lossless,
  which the Go DHKEM's `Encapsulate` is not, since it rejects some seeds.
  The multi-challenge game hands the adversary every challenge at once; the
  adaptive game is not proven, and the difference was not bounded.
- **Route blinding, from the ProVerif model.** The specification should make
  a node treat a path ciphertext that arrives beside the onion differently
  from one inside its payload. In the broken variant that derives the
  delegated key from the path ciphertext, the model found a trace that
  feeds `pc_0` to the introduction node as a blinded hop's path ciphertext.
  As specified that needs `dsk(ss_0)`, and the path never publishes
  `pk(dsk(ss_0))`; a specification should keep it that way or make the
  distinction explicit. The identity hiding equivalence assumes the
  introduction node's outgoing link is unobserved; whoever watches that link
  sees which node receives the packet, in BOLT 4 as here.
- **Goose: `NewPacket` is specified, not proven.** `NewPacketSpec` is a
  `Prop` that no theorem proves or assumes. Proving it needs contracts for
  `kem.Encapsulate` and `io.ReadFull` and a translation of `NewPacket`.

## In flight

Check these before starting anything, since another session may hold them.

- **Combiner decision**, <https://github.com/Roasbeef/pq-sphinx/issues/1>.
  Open, nobody working on it.
## Next, in order

The owner set this order on 2026-12-05: the ProVerif model, then Kaiburr.
Both are done and merged. The owner has not ordered the items after them.
The numbering below is the order the items were written in, not a ranking.

What follows is a recommendation, not a ruling. Item 7 (unlinkability) is
done and found no flaw in the format. The route
blinding design note (item 5) is written, and its conclusion is that
blinded paths do not force a change to the packet layout, so the risk it
was ranked first for is lower than it was. The benchmarks (item 4) are
done too, and they settled the ML-KEM backing: the three ML-KEM sets now
run on the lattice code (ADR-006), so the mandatory suite can be chosen on
the numbers in [benchmarks](wiki/implementation/benchmarks.md). The next
items are spec text for blinded paths (item 5) and the suite registry
(item 6). A side item is done: an experiment with Go's `simd/archsimd` on the lattice
arithmetic. It makes a lattice KEM operation take about two thirds of the
time and a hop 7 to 26 percent less, and it is not merged, because the
package is experimental, amd64 only, and the experiment flag slows
unrelated code on the benchmark host. The numbers and the reasons are in
[benchmarks](wiki/implementation/benchmarks.md) and the code is in
`docs/raw/2026-12-05-simd-experiment.md`. Item 3 (the Goose spike) strengthens results
that already exist and changes no decision, so it ranks below these.

1. **Kaiburr in Go.** Done and merged to `main` on 2026-12-05.
   `kem/lattice.go` is a rank-generic ML-KEM and `kem/kaiburr.go` has the
   three sets, all with du = dv = 12, in `kem.All()`. At k = 2, 3 and 4 with
   ML-KEM's noise and compression, which are now the exported ML-KEM sets,
   it equals circl on 50 seeds each and, at k = 3 and 4, `crypto/mlkem` on
   10 (`TestGenericMatchesMLKEM`). At k = 7, 18 and 24 the
   SHA-256 of the first 600 lines of output (100 iterations) equals that of
   the reference C program's `test_vectors` for all three sets
   (`TestKaiburrMatchesReference`). The authors publish no known-answer
   files, so the reference program's output is the only reference data. The
   three size-only Kaiburr entries in `kem/sizes.go` are gone, and
   `TestEndToEnd` runs each scheme at 1, 2, 5 and `min(20, MaxHops)` hops,
   which is 8 for Kaiburr-4608 and 6 for Kaiburr-6144. `ParsePublicKey`
   rejects a coefficient not below q, which the reference code does not.
   Not done: a constant-time audit and the comparison past the first 100
   iterations. Benchmarks are item 4.
2. **Lean model of the packet algebra.** Done and merged
   to `main` on 2026-12-05, under `docs/formal/lean/`. What is
   proven, with no `sorry` and only Lean's standard axioms:
   - P1, round trip (`deliver_wrap`, `peel_wrapAux_forward`,
     `peel_wrapAux_final`): the packet the wrap builds for a hop peels into
     its payload and exactly the packet built for the next hop, or into its
     payload alone at the last hop.
   - P2, filler (`filler_correct`, `forwardThrough_wrap`, from the
     invariant `tail_wrapAux`): after every forwarding hop, the final hop's
     routing info ends in exactly the filler the origin computed, for any
     frame lengths that fit in R. It needs nothing of the parser.
   - P3, parser safety (`peel_safe`, `boundsCheck_eq_go`): `peel` fails or
     returns slices inside the routing info and a well-sized next packet,
     and its bounds check rejects exactly what the Go check rejects under
     BigSize and the 41-byte floor.
   - BigSize (`bigSize_lawful`): decodes what it encodes below `2^64`.

   Over arbitrary keystreams and an opaque HMAC, assuming ciphertexts of C
   bytes and tags of 32, `R < 2^64`, and that the tag of each packet built
   for a hop after the first is not all zero (a zero `next_hmac` ends the
   route; about `2^-256` per hop). What is not proven or not modelled: the
   model is hand-written, not extracted, so nothing ties it to the Go
   mechanically except through the Goose proofs below and the differential
   check; the HMAC's inputs, the key derivation, the version byte and
   `DecodePacket` are outside this model of the packet algebra (the KEM and
   the failure path were modelled later, in `Kem.lean` and `Failure.lean`);
   and nothing about an adversary is modelled. The vector check takes each hop's HMAC
   from its packet and recovers the padding from the final hop, and the
   vectors exercise only the one-byte BigSize form.
3. **Goose and Perennial spike.** Perennial
   (<https://github.com/mit-pdos/perennial>) is now Lean 4 on iris-lean,
   with goose in the same repository translating Go source into a Lean
   model. That would let P1 to P3 be proved of the Go code itself and not
   of a transcription, and a proved triple for `Process` rules out panics.
   When this item was written, on 2026-12-05, nothing had been tried, and
   the plan was to start by running goose on `generateFiller` alone, one
   small pure function, to learn whether goose accepts this code. It does;
   see the result below. Perennial pins `leanprover/lean4:v4.36.0`, which is among the
   toolchains installed here. Its README says it has a crash semantics and
   a crash adequacy theorem but no crash program logic yet, which bears on
   the replay-log item below. All of this is from the README as read on
   2026-12-05. Done since, on 2026-12-08: the codec, `frameSize`,
   `xorBytes`, `generateFiller` and `Process` are proved in
   [formal/goose/](formal/goose/README.md). Its own next steps, in order:
   translate `Params.Validate` (whose bound, added for issue 11, should
   then replace `hbound`), remove the array
   equality hypothesis, prove `NewPacketSpec` (which with `wpProcess` would
   give P1 for the Go code), then `Router.Process` and the replay log.
4. **Benchmarks.** Done on 2026-12-05:
   [wiki/implementation/benchmarks.md](wiki/implementation/benchmarks.md),
   with the verbatim output in `docs/raw/`. `make bench` runs them. Two
   runs, on one Intel machine that was not idle, medians of five passes.
   The first run showed the slowdown under circl, and the second was made
   after the ML-KEM sets moved to the lattice code (ADR-006). In
   microseconds per hop for `Process` in the second run: lightning-onion
   236.7, ML-KEM-768 129.7, DHKEM-secp256k1+ML-KEM-768 246.9 and
   Kaiburr-1792 347.9. In the first run, circl-backed ML-KEM-768 was
   1,362.1 and that hybrid 1,685.6. The cause of the circl slowdown is
   inferred (AVX and SSE code mixing). The SIMD experiment reproduced the
   same slowdown in this repository's own vector code and removed it with
   one VZEROUPPER, which supports the inference; circl's assembly has still
   not been read. Not done: arm64
   beyond a smoke run, an idle machine, and any tuning.
5. **Route blinding.** The design note is written, on 2026-12-05:
   [wiki/concepts/route-blinding.md](wiki/concepts/route-blinding.md).
   Blinded paths are feasible on this format. A lattice KEM key cannot be
   tweaked, so the recipient hands each hop a fresh key through a
   ciphertext encapsulated to that hop's node key. The note gives three
   constructions and recommends the one where the blinded path carries a
   derived KEM public key per hop. None of them changes the packet layout
   or the test vectors. The cost is one extra ciphertext in the onion per
   blinded hop, which takes Kaiburr-1792 from 20 hops to 17 on a route
   ending in a three-hop blinded path. When the note was written, all of it
   was argued in prose and computed from the size formula, with nothing
   implemented, modelled or measured. It is modelled in ProVerif since (see
   above); it is still not implemented, specified in the spec or measured,
   and trampoline was reasoned about from memory with no source read. The owner chose that construction on 2026-12-05 (ADR-005). Next
   for this item: draft spec text for the blinded path encoding and the two
   fields that carry a path ciphertext, then a ProVerif variant with a
   blinded hop, since the claim that the recipient knowing a hop's derived
   key is harmless is so far only an argument. The ProVerif model is done
   (see above); the spec text is still to write, and it should take up the
   model's point about path ciphertexts beside and inside the onion.
6. **Suite registry.** Once the owner picks: version bytes in the spec, a
   `Suite` table in the code, vectors regenerated.
7. **Unlinkability in ProVerif and Tamarin.** Done on 2026-12-05; the
   result and its limits are in the plan's step 3 and in
   `docs/formal/proverif/unlinkability.md`. `make proverif-step3` (77 jobs,
   about eight and a half minutes) and `make tamarin` rerun it; both passed
   on that date. Still open there: a second honest hop inside the
   equivalence games, XOR inside the equivalences, frames of different
   lengths, routes longer than three hops, and the TI results for the three
   HMAC variants, which end without a trace. Before step 4 is
   scoped, read Camenisch and Lysyanskaya 2005 and Appendix E of Kuhn, Beck
   and Strufe first-hand; the plan currently has both second-hand.
8. **Persistent replay log** with pruning, when there is an integration
   target.

## Working conventions the owner has set

- Subagents run on Sonnet or Opus as the work needs, not on the top tier by
  default.
- Installing proof tools on the development machine is fine. Changing a
  trust or security setting (a Homebrew tap, for instance) is asked about
  first, each time.
- The GitHub repository is public as of 2026-12-07, under the MIT license.
- The rest of the stack is designed in sibling repositories, private for
  now: `pq-lightning-channels` (the channel type), `pq-lightning-gossip`
  (gossip and invoice signatures) and `pq-bolt-noise` (the BOLT 8
  handshake, which imports this repository's `kem` package). Each starts
  as a design draft under its `docs/`.
- This file is kept current as work lands, since the next reader may be a
  different agent with none of this session's context.

## Known weaknesses

- The secp256k1, secp384k1 and secp512k1 DHKEMs are not constant time. The
  secp384k1 one is variable time with the hop's long-term key, the secp512k1
  one makes no constant-time claim, and the secp256k1 one
  uses a library ECDH call with no constant-time claim. The P-521 one uses
  `crypto/ecdh`, whose backend states it is constant time; nothing here has
  measured it.
- The P-521 and secp512k1 schemes have no recorded benchmark.
- The secp512k1 group has no known-answer test against an outside source,
  and `testdata/vectors.json` has no route for the secp512k1 schemes.
- The Goose snapshot under `docs/formal/goose/` was not regenerated after
  the secp512k1 change, and `make goose` was not run.
- `DecryptError` strips one layer per hop of the route, not BOLT 4's fixed
  27, so its timing shows the route's length to whoever can time the origin
  node.
- Secrets are not zeroized.
- `attribution_data`, onion messages and trampoline are not implemented.
- No independent implementation has consumed the test vectors.
- The lattice code in `kem/lattice.go` has had no constant-time audit. It
  now carries all six lattice sets, the three ML-KEM sets and the three
  Kaiburr sets, so the exposure is larger than when only Kaiburr used it. It
  avoids secret-dependent branches and division in the obvious places and
  nothing has checked that.
- The slowdown of circl's ML-KEM on amd64 has not been reported to circl,
  and nobody has checked whether it is already known there.
- Only the first 100 of the Kaiburr reference program's 10,000 iterations
  were compared with the Go output.
- The ProVerif trace model covers two honest hops (`two-honest.pv`), but
  the equivalence games have one honest hop, XOR is not inside them, and
  routes stop at three hops. The replay log is an assumption, not something
  the model derives.
