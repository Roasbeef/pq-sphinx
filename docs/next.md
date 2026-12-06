# Current handoff

Written 2026-12-05 against `main` at `5c653a6`, which is pushed. Every
claim below was checked against that tree on that date; re-baseline it, do
not carry it forward.

## Where it is

The KEM Sphinx packet format works end to end in Go for eleven schemes:
ML-KEM-512, 768 and 1024, Kaiburr-1792, -4608 and -6144, hashed-ElGamal
DHKEMs over secp256k1 and secp384k1, and three hybrids. A packet is built by
`NewPacket`, peeled by `Process` at each hop, and a failure message makes the return trip through
`EncryptError`, `WrapError` and `DecryptError`.

`make check` passes: gofmt, vet, `go test -race -count=1 ./...` and then
`go test -count=1 -cover ./...` (93.8% of statements in the root package,
95.6% in `kem`), and the doc link check. The two test commands are separate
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
(parser safety) proven and the model checked against all three test
vectors. `make lean` builds it; `make check` does not, since it needs
`elan`. These are functional properties. Nothing about the scheme's
security is proven. See [formal/lean/README.md](formal/lean/README.md).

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
defines `Kaiburr1792`, `Kaiburr4608` and `Kaiburr6144` on it. It is checked
in two ways. At k = 3 and k = 4 with ML-KEM's noise and compression the
generic code equals circl (50 seeds each) and `crypto/mlkem` (10 seeds each).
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
  this format differs). Steps 1 and 2 done, the rest plan only.
- [formal/lean/](formal/lean/README.md): the Lean model, its proofs, and
  its check against the vectors.
- [formal/proverif/](formal/proverif/README.md): the ProVerif model, its
  queries, and the expected results `make proverif` checks against.
- [adr/](adr/README.md): four decisions.
- [index.md](index.md) and `wiki/`: the knowledge base, maintained under the
  rules in `AGENTS.md`.
- `testdata/vectors.json`: three complete routes. Regenerated once on
  2026-12-05 when the version byte was added to the HMAC input.

## Rulings already made

Do not re-litigate these without new information. Each has an ADR.

- The KEM is a parameter; the packet code names no scheme (ADR-001).
- ML-KEM is backed by circl and cross-checked against `crypto/mlkem`
  (ADR-001).
- The next hop's ciphertext is a fixed field in the frame, and the final
  frame omits it (ADR-002).
- BOLT 4's ciphers, labels and failure scheme are unchanged; there is no
  SPRP payload (ADR-003).
- Hybrids use the split-key PRF combiner (ADR-004).
- Route blinding gives each blinded hop a KEM key pair derived from a
  ciphertext to its node key, and stays hybrid under a hybrid suite
  (ADR-005). A direction, not yet spec text or code.
- One suite per packet. Mixed-scheme routes are out.
- The packet HMAC covers the version byte, and a KEM key serves one suite
  only (spec, KEM requirements and Integrity).
- The proof targets for anonymity are layer unlinkability and tail
  indistinguishability, not the original four properties (formal plan).

## Deliberately left open

These are the owner's calls. Nothing in the code presumes an answer.

- **Which suite is mandatory, and its `max_hops`.** The spec lists
  candidates and assigns no version byte. The tests use version 1.
- **Whether the onion KEM key is the BOLT 8 transport key.** The Delving
  post assumes so.
- **The secp384k1 rationale.** The owner's note says a speedup in finding
  elliptic curve discrete logs motivates the larger curve and keeps hybrids
  worthwhile. The source is a rumor, reported on 2026-12-05, that an N-bit
  curve gives N/3 bits of security; see
  [wiki/sources/ecdlp-claims-2026.md](wiki/sources/ecdlp-claims-2026.md).
  Whether the rumored result exists is open, and the secp384k1 hybrids
  stand as a hedge until it is settled.
- **The combiner.** Split-key PRF, as in Stainton's paper, or a single-hash
  combiner. Depends on the QROM question in the formal plan. Tracked in
  <https://github.com/Roasbeef/pq-sphinx/issues/1>.
- **The ML-KEM backing.** ADR-001 chose circl. The benchmarks show it makes
  a hop several times slower on amd64 than a pure Go ML-KEM would, through
  its effect on the SHA-256 that follows it. The options are to keep circl
  and accept or work around that, to move the three ML-KEM sets to the
  standard library's `crypto/mlkem` (which has no ML-KEM-512), or to move
  them to the generic code in `kem/lattice.go` (which would need the
  eta = 3 sampler for ML-KEM-512, and has had no constant-time audit).
  Nothing has been changed. The slowdown has not been reported to circl,
  and nobody has checked whether it is already known there.
- **Two details of route blinding.** The owner chose the delegated key
  (ADR-005). Still open: whether a cheaper second mechanism for paths given
  to one payer is worth specifying, and whether a node holds a separate key
  for path ciphertexts.

## In flight

Check these before starting anything, since another session may hold them.

- **Combiner decision**, <https://github.com/Roasbeef/pq-sphinx/issues/1>.
  Open, nobody working on it.
- **Step 3 of the formal plan, unlinkability** (item 7 below). Work was in
  progress when this was written and none of it is committed. Its files are
  untracked in the working tree: `equiv-*.pvl`, `lu*.pv`, `ti*.pv`,
  `two-honest.pv`, `kem-leaky.pvl`, `kem-malleable.pvl`,
  `broken-mac-no-ct.pvl`, `gen-games.py` and `run-step3.sh` under
  `docs/formal/proverif/`, and `docs/formal/tamarin/`. Nothing on this page
  or in the plan reports a result from them, because none has been
  verified. Before relying on any of it, run its runner, read the results
  against its claims, and check that each broken variant fails the property
  it should. Do not start a second attempt at step 3 without looking there
  first.

## Next, in order

The owner set this order on 2026-12-05: the ProVerif model, then Kaiburr.
Both are done and merged. The owner has not ordered the items after them.
The numbering below is the order the items were written in, not a ranking.

What follows is a recommendation, not a ruling. Item 7 (unlinkability) is
already in flight and should be finished and verified first, since it is
the last check that can still find a flaw in the format itself. The route
blinding design note (item 5) is written, and its conclusion is that
blinded paths do not force a change to the packet layout, so the risk it
was ranked first for is lower than it was. The benchmarks (item 4) are
done too, and they turned up a decision that now ranks first: the ML-KEM
backing. On an Intel machine a hop under circl's ML-KEM-768 costs 1,362
microseconds, and about 200 with the pure Go lattice code already in
`kem/lattice.go`, because SHA-256 runs about forty times slower after
circl's assembly. See "Deliberately left open". Until that is settled, the
cost of every suite that contains ML-KEM is unknown on amd64, and the
mandatory suite cannot be chosen on numbers. After it, the next items are
spec text for blinded paths (item 5) and the suite registry (item 6).
Item 3 (the Goose spike) strengthens results that already exist and
changes no decision, so it ranks below these.

1. **Kaiburr in Go.** Done and merged to `main` on 2026-12-05.
   `kem/lattice.go` is a rank-generic ML-KEM and `kem/kaiburr.go` has the
   three sets, all with du = dv = 12, in `kem.All()`. At k = 3 and 4 with
   ML-KEM's noise and compression it equals circl on 50 seeds and
   `crypto/mlkem` on 10 (`TestGenericMatchesMLKEM`). At k = 7, 18 and 24 the
   SHA-256 of the first 600 lines of output (100 iterations) equals that of
   the reference C program's `test_vectors` for all three sets
   (`TestKaiburrMatchesReference`). The authors publish no known-answer
   files, so the reference program's output is the only reference data. The
   three size-only Kaiburr entries in `kem/sizes.go` are gone, and
   `TestEndToEnd` runs each scheme at 1, 2, 5 and `min(20, MaxHops)` hops,
   which is 8 for Kaiburr-4608 and 6 for Kaiburr-6144. `ParsePublicKey`
   rejects a coefficient not below q, which the reference code does not.
   Not done: a constant-time audit, benchmarks, and the comparison past the
   first 100 iterations.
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
   mechanically; the HMAC's inputs, the KEM, key derivation, the version
   byte, `DecodePacket` and the failure path are outside it; and nothing
   about an adversary is modelled. The vector check takes each hop's HMAC
   from its packet and recovers the padding from the final hop, and the
   vectors exercise only the one-byte BigSize form.
3. **Goose and Perennial spike.** Perennial
   (<https://github.com/mit-pdos/perennial>) is now Lean 4 on iris-lean,
   with goose in the same repository translating Go source into a Lean
   model. That would let P1 to P3 be proved of the Go code itself and not
   of a transcription, and a proved triple for `Process` rules out panics.
   Nothing has been tried. Start by running goose on `generateFiller`
   alone, which is one small pure function, to learn whether goose accepts
   this code. Perennial pins `leanprover/lean4:v4.36.0`, which is among the
   toolchains installed here. Its README says it has a crash semantics and
   a crash adequacy theorem but no crash program logic yet, which bears on
   the replay-log item below. All of this is from the README as read on
   2026-12-05.
4. **Benchmarks.** Done on 2026-12-05:
   [wiki/implementation/benchmarks.md](wiki/implementation/benchmarks.md),
   with the verbatim output in `docs/raw/`. `make bench` runs them. One
   run, on one loaded Intel machine, medians of five passes. In
   microseconds per hop for `Process`: lightning-onion 236.7, the two
   DHKEMs 127.0 and 86.5, Kaiburr-1792 349.1, Kaiburr-4608 1,131.3,
   Kaiburr-6144 1,820.6, and the circl-backed ML-KEM-768 1,362.1. That last
   figure is the slowdown described above and not the cost of the scheme:
   with the pure Go lattice code at the same parameters it was 198.7, in a
   throwaway experiment that is not in the tree. The cause of the slowdown
   is inferred (AVX and SSE code mixing), not confirmed. Not done: arm64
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
   ending in a three-hop blinded path. All of it is argued in prose and
   computed from the size formula. Nothing is implemented, modelled or
   measured, and trampoline was reasoned about from memory with no source
   read. The owner chose that construction on 2026-12-05 (ADR-005). Next
   for this item: draft spec text for the blinded path encoding and the two
   fields that carry a path ciphertext, then a ProVerif variant with a
   blinded hop, since the claim that the recipient knowing a hop's derived
   key is harmless is so far only an argument.
6. **Suite registry.** Once the owner picks: version bytes in the spec, a
   `Suite` table in the code, vectors regenerated.
7. **Unlinkability in ProVerif or Tamarin.** Step 3 of the formal plan:
   layer unlinkability and tail indistinguishability as equivalences, on
   top of the step 2 model, whose honest hop already processes any packet
   under any associated data. Two things from step 2 bear on it. A rule
   that lets the adversary flip bits of an encrypted field it cannot read
   made ProVerif not terminate, and that is the tagging adversary these
   games are about, so either find another way to state it or move to
   Tamarin, which has XOR built in. And the broken variant to run first is
   constant padding, which the tool has to break before a proof on random
   padding means anything. Before step 4 is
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
- The GitHub repository stays private until the owner says otherwise.
- This file is kept current as work lands, since the next reader may be a
  different agent with none of this session's context.

## Known weaknesses

- Neither DHKEM is constant time. The secp384k1 one is variable time with
  the hop's long-term key, and the secp256k1 one uses a library ECDH call
  with no constant-time claim.
- `DecryptError` strips one layer per hop of the route, not BOLT 4's fixed
  27, so its timing shows the route's length to whoever can time the origin
  node.
- Secrets are not zeroized.
- `attribution_data`, onion messages and trampoline are not implemented.
- No independent implementation has consumed the test vectors.
- The lattice code in `kem/lattice.go` has had no constant-time audit. It
  avoids secret-dependent branches and division in the obvious places and
  nothing has checked that.
- Only the first 100 of the Kaiburr reference program's 10,000 iterations
  were compared with the Go output.
- The ProVerif model has one honest key, so a route through two different
  honest hops is not covered, and its replay log is an assumption, not
  something it derives.
