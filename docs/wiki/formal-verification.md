---
title: Formal verification across the stack
type: overview
updated: 2026-12-08
sources: [README.md, Makefile, docs/next.md, docs/formal/plan.md, docs/formal/lean/README.md, docs/formal/easycrypt/README.md, docs/formal/vcvio/README.md, docs/formal/goose/README.md, docs/formal/lean/PqSphinx/Kem.lean, docs/formal/lean/PqSphinx/KemPacket.lean, docs/formal/lean/PqSphinx/KemDH.lean, docs/formal/lean/PqKaiburr/README.md, docs/formal/proverif/README.md, docs/formal/proverif/unlinkability.md, docs/formal/tamarin/README.md]
---

# Formal verification across the stack

This page lists the formal verification and model-based testing done so far
in pq-sphinx and its three sibling repositories, with what each result covers
and how to rerun it. Six kinds of evidence appear, and they are not
interchangeable. A proof (Lean) holds for every input of a hand-written model.
A program proof (Goose and Perennial) holds for a translation of the Go code
itself. A game-based proof (EasyCrypt, VCV-io) bounds an adversary's advantage
against a model of a scheme by its advantage against assumed primitives.
Bounded model checking (TLC) and randomized model checking (P) explore a small
instance of a protocol. Symbolic protocol analysis (ProVerif, Tamarin) treats
every primitive as ideal and messages as terms. Testing runs the Go code on
chosen or random inputs. None of it shows that any scheme is secure.

The three sibling repositories were private on 2026-12-08, so the links into
them resolve only for readers with access.

## pq-sphinx

The plan, the property names P1 to P12 and the order of work are in
[the formal plan](../formal/plan.md). Steps 1 to 3 are done, and the combiner
half of step 4 (P9) is done for classical adversaries.

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| Lean 4, proof ([packet model](../formal/lean/README.md)) | P1 (round trip), P2 (filler) and P3 (parser safety) for every route length and every combination of frame lengths that fits, with no `sorry` and only Lean's standard axioms. | A transcription of the Go code, not an extraction. Keystreams and the HMAC are abstract, and this row starts after decapsulation. The failure path, `DecodePacket` and the version check are not modelled. P1 assumes the embedded tags are nonzero. Nothing about an adversary. | `make lean` |
| Lean 4, proof ([KEM structure](../formal/lean/README.md#the-kem-as-a-structure-with-laws)) | A KEM is a structure whose ciphertext-size law is a field. P1 holds from encapsulation to decapsulation for any such KEM whose encapsulations on the route round trip, and with no such hypothesis for a perfectly correct one. The hybrid of two perfectly correct KEMs is perfectly correct for any combiner, so nested hybrids are too. | Functional correctness only: nothing about IND-CCA security or what the combiner must be. A Diffie-Hellman KEM over an abstract group is proven perfectly correct. ML-KEM and Kaiburr are specified with a nonzero decapsulation failure rate, so they and every hybrid the Go code defines get the conditional form. No Go scheme or curve is shown to be an instance. The key schedule is abstract. | `make lean` |
| Lean 4, proof ([`PqKaiburr`](../formal/lean/PqKaiburr/README.md)) | The field arithmetic, compression, noise samplers and bit packing of `kem/lattice.go` compute the FIPS 203 and Kaiburr formulas for every input in range, including the overflow facts and the Kaiburr noise distribution at t = 4, 6 and 8. | No NTT, inverse NTT or ring multiplication. Hand transcription. Nothing about KEM correctness, IND-CCA security, decryption failure or constant time. | `make lean` |
| Lean 4, differential check against the Go code ([the check](../formal/lean/README.md)) | The model agrees with `NewPacket` on 42 routes and 327 hops (every hop count from 1 to 20, exact and one-byte-short fills, BigSize boundaries, the largest payload, ten schemes), with `Process`'s verdict on 39 single packets of which 30 are rejections, and on 5 routes `NewPacket` refuses. Each HMAC is computed in Lean from the shared secret. No disagreement was found. | Testing, not proof: agreement on these inputs says nothing about others. The keystream and the shared secret are supplied by the Go side. The 5- and 9-byte BigSize forms appear only in rejected packets. | `make lean` |
| Goose and Perennial in Lean 4, program proof ([Goose project](../formal/goose/README.md)) | The Go functions `bigSizeLen`, `readBigSize`, `appendBigSize` (with the codec round trip), `frameSize`, `xorBytes` and `generateFiller`, translated by Goose, compute what the Lean model's `bigSizeLen`, `bigSizeDec`, `bigSizeEnc`, `frameLen` and `filler` compute. Each theorem depends on no axiom beyond Lean's three. | `generateFiller` holds under two named contracts, for `deriveKey` and `keystream`, and bounds that keep Go's `int` from overflowing. `Process` and `NewPacket` are not proved. The translation and Perennial's semantics of Go are trusted. | `make goose` |
| EasyCrypt, game-based proof ([combiner](../formal/easycrypt/README.md)) | P9 for classical adversaries: the hybrid's IND-CCA advantage is at most one half's IND-CCA advantage plus the PRF advantage of the keyed function, against explicit reductions, plus twice that half's decapsulation failure probability. It holds for any combiner in which the secure half's PRF input includes the other half's ciphertext, which covers the Go combiner. A negative control proves that a combiner without that property loses all security once one half is broken. | One key pair and one challenge ciphertext. Classical adversaries. A model: the PRF stands for HMAC-SHA256 under the label, and the two halves have independent keys. The halves' own IND-CCA security and a bound on ML-KEM's failure probability are assumed, not proven. | `make easycrypt` |
| Lean 4 over VCV-io, game-based proof ([combiner](../formal/vcvio/README.md)) | The same statement as the EasyCrypt row, proven separately over VCV-io's own KEM, IND-CCA and PRF definitions, with the same bound. No `sorry` and only Lean's standard axioms. | The same limits, and the PRF input must determine both ciphertexts. No concrete instance was built, and this proof has had no independent review beyond its agreement with the EasyCrypt one. A separate lake project that needs Mathlib. | `make vcvio` |
| ProVerif 2.05, symbolic trace properties ([header model](../formal/proverif/README.md)) | With one honest hop on routes of one to three hops, integrity (P4), payload secrecy (P5), replay safety (P8, given the replay log) and failure attribution (P10) hold under an implicit-rejection and an explicit-rejection KEM. Four broken variants each make the matching property false. `two-honest.pv` gives P4, P5 and P8 at two honest hops. | Ideal primitives. The stream cipher is encryption of a term, so XOR, offsets and the filler are absent. The replay log is an assumption. Malleability is one layer deep and cannot flip bits of an unknown field. | `make proverif`; `two-honest.pv` runs under `make proverif-step3` |
| ProVerif 2.05, symbolic equivalence ([unlinkability](../formal/proverif/unlinkability.md)) | Five layer unlinkability games and three tail indistinguishability games, routes of two and three hops with the honest hop at each position, all true under implicit, explicit and malleable KEM models. Zero padding fails all three TI games, an HMAC without routing info, `ad` or ciphertext fails LU, no replay log fails both, a leaky KEM fails all. | The routing info is four equal slots, so frame lengths and BigSize are absent. One challenge, one honest hop, at most three hops. The adversary replaces slots and cannot XOR into them. TI for the three HMAC variants ends "cannot be proved" with no trace. | `make proverif-step3` (77 jobs) |
| Tamarin 1.12.0, symbolic trace with XOR ([tagging model](../formal/tamarin/README.md)) | With the routing info under the HMAC, no XOR of a nonzero `d` into the forwarded field gets past the honest hop (`blind_flip` falsified). With it left out, Tamarin finds the tagging attack. | One forwarded field, no frame or filler, one origin packet, and the honest hop processes only the origin node's secrets. A trace property, not an equivalence. | `make tamarin` |
| Go tests, fuzzing and mutation | Coverage of 93.8% of statements in the root package and 95.6% in `kem` (2026-12-07). Twenty-second runs of `FuzzProcess` and `FuzzFrame` found nothing. A hand mutation pass over 24 sites left one survivor, an equivalent mutant. The failure path reproduces BOLT 4's "Returning Errors" vector. | Nothing about an adversary. The vectors are self-generated and no independent implementation has consumed them. | `make check`, `make fuzz` |

## pq-lightning-channels

The models check the turn-taking update protocol of the channel's
[turn protocol spec](https://github.com/Roasbeef/pq-lightning-channels/blob/main/docs/spec/turn-protocol.md),
properties P1 to P8, as recorded in its
[README](https://github.com/Roasbeef/pq-lightning-channels/blob/main/README.md).

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| TLA+ with TLC 2.19, bounded model checking ([tla](https://github.com/Roasbeef/pq-lightning-channels/blob/main/tla/README.md)) | Every behaviour within the bounds satisfies the invariants and `TurnLiveness`: `Safety.cfg` (2 HTLC ids, 1 fault) 16,515,010 distinct states, `Faults.cfg` (1 id, 6 faults, 1 corruption) 85,486, `Liveness.cfg` (1 id, 3 faults, 1 corruption) 42,553. The witness and six mutants, each removing one rule, are refuted. | A small instance. No amounts, keys, transactions or wire format. The peer is honest apart from a corrupted signature. Liveness is checked only at one HTLC id. No forwarding (P9). | `make tla` |
| P 3.0.4, randomized model checking ([pmodel](https://github.com/Roasbeef/pq-lightning-channels/blob/main/pmodel/README.md)) | One monitor per property P1 to P8. The three honest cases found 0 bugs in 2,000 schedules each, and each of the six mutant profiles fired its monitor. Persist and send are separate steps, so a crash between them is explored. | A sample of schedules, not a coverage claim. Liveness is only a drain at the end of each bounded run. Same omissions as the TLA+ model. | `make pmodel` |
| Replay bridge, model against code ([chanfsm](https://github.com/Roasbeef/pq-lightning-channels/blob/main/chanfsm/README.md)) | The P model's recorded traces replayed into the Go state machine: 4162 lines, 2066 inputs, 56 completed turns, no divergence. | Only the recorded honest traces. Three differences are mapped by design. | `make check` (`TestPModelBridge`) |
| Deterministic simulation and Go tests ([chanfsm](https://github.com/Roasbeef/pq-lightning-channels/blob/main/chanfsm/README.md)) | Two machines with real keys in all three signature modes, crashes at every write, failed writes and two byzantine events, with invariants checked after every step. One PQC run had 88 failed writes and took 76 of the 126 table entries. `TestTableConformance` takes every entry. Coverage: `chanfsm` 97.6%, `chansig` 95.7%, `ledger` 96.6%, `pqsig` 95.5%. A ledger mutation pass caught 49 of 50 mutants. | The mutation pass predates the latest rulings and was not rerun. The simulation uses tree depth 4 and does not model a lost write. | `make check` |

## pq-lightning-gossip

This repository has no formal models and no code; it holds an analysis, a
draft spec and a size script
([README](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/README.md)).

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| Size script and doc check ([sizes script](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/wiki/implementation/sizes-script.md)) | The spec's size tables are exactly the output of `scripts/sizes.py`, and every relative link, wiki frontmatter and index entry is in place. | Arithmetic from field layouts, not measurement. No implementation, no test vectors, no model. The [security properties](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/wiki/concepts/security-properties.md) are argued in prose. | `make check` |

## pq-bolt-noise

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| ProVerif 2.05, symbolic trace and equivalence ([model](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/formal/proverif/README.md)) | Under both KEM libraries: responder authentication after act two and initiator authentication at the first transport message as injective agreement, secrecy and forward secrecy of transport messages, and identity hiding of the initiator as observational equivalence. Forward secrecy of the responder's first flight is false without initiator authentication, a finding the spec now restricts. Four broken variants fail. Eight variants in all, 49 seconds on 2026-12-07. | Ideal primitives. One message each way, no key rotation. Static keys revealed only after all sessions, ephemeral keys never. No key shared with the onion. Identity hiding is against an attacker without the responder's key. | `make proverif` |
| Go tests, property tests and fuzzing ([handoff](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/next.md)) | The handshake for all 14 schemes, bit-flip rejection including a rapid property test, BOLT 8's message encryption vectors, and self-generated vectors for three schemes. Removing each of 33 checks made a test fail except one. Coverage 99.7% of statements. `FuzzRecvActOne` and `FuzzRecvActFour` ran 30 seconds each with no failure. | The vectors are self-generated. Nothing about timing. | `make check`, `make fuzz` |

## What none of this shows

No scheme, packet format or protocol in the stack has a security proof. The
symbolic results assume ideal primitives and say nothing about a quantum
adversary or about ML-KEM or Kaiburr themselves. The combiner result (P9 in
pq-sphinx) is for classical adversaries in the single-challenge game, about a
model of the combiner, and it assumes the security of the halves and of HMAC.
The Lean and protocol models are hand-written, so a change to the Go code can
leave them stale. Three things tie a model to the code mechanically: the Goose
proofs, which cover the codec and the filler and not `Process` or `NewPacket`,
the Lean differential check, and the channels replay bridge. The model checks
cover small bounded instances. Timing, constant-time behaviour, dropping,
delaying and probing are outside every model, and no independent
implementation has consumed any repository's vectors.

## Not yet done

- **pq-sphinx.** The rest of step 4: carrying P9 to many challenges per
  node key, the Diffie-Hellman KEM's own IND-CCA security, quantum
  adversaries, and a computational reduction for P5 and P6. Step 5: the
  replay log under crashes in TLA+ or P, waiting on an integration target.
  In Goose, `Process` against the model's `peel`, which first needs the type
  definitions of `kem` and `chacha20` translated, and then `NewPacket`. In
  the equivalence games, a
  second honest hop, XOR, frames of different lengths, routes over three hops,
  and the three TI results without a trace. P11 and P12 are untested. A
  ProVerif variant with a blinded hop, for route blinding. The NTT and ring
  multiplication in `PqKaiburr`.
- **pq-lightning-channels.** The MuSig2 half, whose nonce flow is argued and
  not model checked; the exit is the models catching a mutant that re-signs on
  retransmission. A rule for the end of the tree. Forwarding (P9) in the
  ledger and then the models. Liveness at two HTLC ids, not attempted. An
  independent review of `ledger/` and `pmodel/`.
- **pq-lightning-gossip.** No model is planned. Test vectors for the node id
  and the root computation wait on the base layer's BIP text
  ([handoff](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/next.md)).
- **pq-bolt-noise.** A ProVerif variant in which one static key serves both
  this handshake and the pq-sphinx onion. Whether the Post Quantum Noise
  proof carries over to the spec's departures from the paper is unchecked.
