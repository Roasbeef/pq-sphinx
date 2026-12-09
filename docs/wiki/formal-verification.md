---
title: Formal verification across the stack
type: overview
updated: 2026-12-09
sources: [README.md, Makefile, docs/next.md, docs/formal/plan.md, docs/formal/lean/README.md, docs/formal/easycrypt/README.md, docs/formal/vcvio/README.md, docs/formal/goose/README.md, docs/formal/lean/PqSphinx/Kem.lean, docs/formal/lean/PqSphinx/KemPacket.lean, docs/formal/lean/PqSphinx/KemDH.lean, docs/formal/lean/PqSphinx/Failure.lean, docs/formal/lean/PqKaiburr/README.md, docs/formal/proverif/README.md, docs/formal/proverif/unlinkability.md, docs/formal/proverif/blinding/README.md, docs/formal/tamarin/README.md]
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
them resolve only for readers with access. The second round of work on
2026-12-08 was merged to `main` in each of them (`fv2-round` in
pq-bolt-noise, `fv2-lean` in pq-lightning-gossip and pq-lightning-channels),
so the links point at `main`. On 2026-12-09 the sibling rows were compared
with each repository's READMEs and handoff as they stand on `main`: the
state counts, the schedule counts, the call counts, the coverage figures, the
variant counts and the axiom statements agree. Nothing in them was rerun for
this page.

## pq-sphinx

The plan, the property names P1 to P12 and the order of work are in
[the formal plan](../formal/plan.md). Steps 1 to 3 are done, and the combiner
half of step 4 (P9) is done for classical adversaries, for one challenge and
for many challenges under one key.

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| Lean 4, proof ([packet model](../formal/lean/README.md)) | P1 (round trip), P2 (filler) and P3 (parser safety) for every route length and every combination of frame lengths that fits, with no `sorry` and only Lean's standard axioms. | A transcription of the Go code, not an extraction. Keystreams and the HMAC are abstract, and this row starts after decapsulation. `DecodePacket` and the version check are not modelled. P1 assumes the embedded tags are nonzero. Nothing about an adversary. | `make lean` |
| Lean 4, proof ([failure message](../formal/lean/README.md#the-failure-message)) | Five theorems over arbitrary `ammag` streams and `um` MACs. A failure built by any hop on a route of any length is attributed to that hop with its message. If a hop corrupts the return path, the origin names that hop, a hop farther from the origin, or no hop. If the origin names a hop, that hop's HMAC verified and no earlier one did. | Attribution under corruption assumes `NoTag`: no hop closer to the origin finds its own valid HMAC, which is the event that no forgery happened; unforgeability is not proven. Key derivation and ChaCha20 are outside the theorems. Nothing about hiding the message length or timing. BOLT 4's attributable failures are not implemented, so not modelled. A transcription of `failure.go`. | `make lean` |
| Lean 4, proof ([KEM structure](../formal/lean/README.md#the-kem-as-a-structure-with-laws)) | A KEM is a structure whose ciphertext-size law is a field. P1 holds from encapsulation to decapsulation for any such KEM whose encapsulations on the route round trip, and with no such hypothesis for a perfectly correct one. The hybrid of two perfectly correct KEMs is perfectly correct for any combiner, so nested hybrids are too. | Functional correctness only: nothing about IND-CCA security or what the combiner must be. A Diffie-Hellman KEM over an abstract group is proven perfectly correct. ML-KEM and Kaiburr are specified with a nonzero decapsulation failure rate, so they and every hybrid the Go code defines get the conditional form. No Go scheme or curve is shown to be an instance. The key schedule is abstract. | `make lean` |
| Lean 4, proof ([`PqKaiburr`](../formal/lean/PqKaiburr/README.md)) | The field arithmetic, compression, noise samplers and bit packing of `kem/lattice.go` compute the FIPS 203 and Kaiburr formulas for every input in range, including the overflow facts and the Kaiburr noise distribution at t = 4, 6 and 8. | No NTT, inverse NTT or ring multiplication. Hand transcription. Nothing about KEM correctness, IND-CCA security, decryption failure or constant time. | `make lean` |
| Lean 4, differential check against the Go code ([the check](../formal/lean/README.md)) | The model agrees with `NewPacket` on 42 routes and 327 hops (every hop count from 1 to 20, exact and one-byte-short fills, BigSize boundaries, the largest payload, ten schemes), with `Process`'s verdict on 39 single packets of which 30 are rejections, and on 5 routes `NewPacket` refuses. Each HMAC is computed in Lean from the shared secret. The failure model agrees with `DecryptError` on 32 failure packets, 23 attributed, BOLT 4's "Returning Errors" vector among them. No disagreement was found. | Testing, not proof: agreement on these inputs says nothing about others. The keystream and the shared secret are supplied by the Go side. The 5- and 9-byte BigSize forms appear only in rejected packets. The check found that `DecryptError` never reads the pad length field. | `make lean` |
| Goose and Perennial in Lean 4, program proof ([Goose project](../formal/goose/README.md)) | The Go functions `bigSizeLen`, `readBigSize`, `appendBigSize` (with the codec round trip), `frameSize`, `xorBytes`, `generateFiller` and `Process`, translated by Goose, compute what the Lean model's `bigSizeLen`, `bigSizeDec`, `bigSizeEnc`, `frameLen`, `filler` and `peel` compute. `Process` is proved on every path, so under its hypotheses it reads and writes no slice out of bounds. Each theorem depends on no axiom beyond Lean's three. | `generateFiller` holds under contracts for `deriveKey` and `keystream`. `Process` holds under six contracts (key derivation, the stream, the packet HMAC, `hmac.Equal`, the `kem.Scheme` methods, `Params.Validate`), a hypothesis that `==` on `[32]byte` is equality, and `hbound`, which the proof does not yet get from `Validate` (issue 11, fixed in the Go code and not yet in the proof). Partial correctness. `NewPacket` is stated and not proved. The translation, Perennial's semantics of Go and 18 skipped `kem` package variables are trusted. | `make goose` |
| EasyCrypt, game-based proof ([combiner and many challenges](../formal/easycrypt/README.md)) | P9 for classical adversaries: the hybrid's IND-CCA advantage is at most one half's IND-CCA advantage plus the PRF advantage of the keyed function, against explicit reductions, plus twice that half's decapsulation failure probability. It holds for any combiner in which the secure half's PRF input includes the other half's ciphertext, which covers the Go combiner. A negative control proves that a combiner without that property loses all security once one half is broken. For any KEM, `mc_from_single` makes the advantage against `q` challenges under one key exactly `q` times one reduction's single-challenge advantage, and the hybrid lemmas are carried to `q` challenges with it. | Classical adversaries. One key pair: no multi-user notion. The multi-challenge game hands over all `q` challenges at once; the adaptive game is not proven. The multi-challenge `_delta` forms need both encapsulation distributions lossless, which the Go DHKEM's is not. A model: the PRF stands for HMAC-SHA256 under the label, and the two halves have independent keys. The halves' own IND-CCA security and a bound on ML-KEM's failure probability are assumed, not proven. | `make easycrypt` |
| EasyCrypt, game-based proof ([one honest hop](../formal/easycrypt/README.md#one-honest-hop)) | For one hop and one honest packet, a header that reuses the sender's KEM ciphertext is accepted only if it is the sender's (`hop_integrity`), and the sender's encrypted body cannot be told from a uniform string (`hop_secrecy`), each bounded by the advantages against the KEM, the key derivation as a PRF, the MAC and the stream as a PRG. Instances for the hybrid are in `HopHybrid.ec`. Negative controls show each game is won with a broken MAC or stream. | One hop, one honest packet, one layer: no route, filler, shift or frame parsing. No replay log, no unlinkability (P6), no failure keys. The secrecy oracle refuses every header under the sender's ciphertext. The key derivation is assumed a PRF keyed through HMAC's message input, a different assumption from the combiner's. HMAC and ChaCha20 are abstract. Classical adversaries. | `make easycrypt` |
| Lean 4 over VCV-io, game-based proof ([combiner](../formal/vcvio/README.md)) | The same statement as the EasyCrypt combiner lemmas, proven separately over VCV-io's own KEM, IND-CCA and PRF definitions, with the same bound. No `sorry` and only Lean's standard axioms. | The same limits, for one challenge, and the PRF input must determine both ciphertexts. No concrete instance was built, and this proof has had no independent review beyond its agreement with the EasyCrypt one. A separate lake project that needs Mathlib. | `make vcvio` |
| ProVerif 2.05, symbolic trace properties ([header model](../formal/proverif/README.md)) | With one honest hop on routes of one to three hops, integrity (P4), payload secrecy (P5), replay safety (P8, given the replay log) and failure attribution (P10) hold under an implicit-rejection and an explicit-rejection KEM. Four broken variants each make the matching property false. `two-honest.pv` gives P4, P5 and P8 at two honest hops. | Ideal primitives. The stream cipher is encryption of a term, so XOR, offsets and the filler are absent. The replay log is an assumption. Malleability is one layer deep and cannot flip bits of an unknown field. | `make proverif`; `two-honest.pv` runs under `make proverif-step3` |
| ProVerif 2.05, symbolic equivalence ([unlinkability](../formal/proverif/unlinkability.md)) | Five layer unlinkability games and three tail indistinguishability games, routes of two and three hops with the honest hop at each position, all true under implicit, explicit and malleable KEM models. Zero padding fails all three TI games, an HMAC without routing info, `ad` or ciphertext fails LU, no replay log fails both, a leaky KEM fails all. | The routing info is four equal slots, so frame lengths and BigSize are absent. One challenge, one honest hop, at most three hops. The adversary replaces slots and cannot XOR into them. TI for the three HMAC variants ends "cannot be proved" with no trace. | `make proverif-step3` (77 jobs) |
| ProVerif 2.05, symbolic trace and equivalence ([route blinding](../formal/proverif/blinding/README.md)) | Construction A of ADR-005 on a path through an introduction node, one blinded hop and the recipient. Payload secrecy, secrecy of the delegated keys, integrity of the encrypted recipient data, and identity hiding of the blinded hop as an equivalence, all true under both KEM libraries. A recipient can read the layers of its own path's hops and not of the hop before its path. Three broken derivations and a leaky KEM fail where they should. | Ideal primitives and terms: no lengths, filler or shift. Assumes a KEM ciphertext does not reveal its key. Identity hiding assumes the introduction node's outgoing link is unobserved. The hybrid `DeriveKeyPair`, fallback to the node key, failure messages and onion messages are not modelled. The honest and adversarial recipient models are separate, since a joint one did not finish. Not specified or implemented in Go. | `make proverif-blinding` (13 jobs, about eight minutes) |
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
| Lean 4, proof ([Lean project](https://github.com/Roasbeef/pq-lightning-channels/blob/main/docs/formal/lean/README.md)) | Two models of the one-time leaf rule, a counter model and a record model of what the Go code does, each with a theorem that no leaf signs two different digests over every trace and a mutant that breaks it. A hand-written model of the Go `ledger` package, with invariants proved for every state one node reaches under arbitrary peer messages: heights, agreement of the node's two views, no HTLC both fulfilled and failed, monotone statuses, persist discipline, and `ledger_no_leaf_reuse`. An accounting of balances proves conservation and that a negative balance is reachable, since the ledger holds no amounts. Only Lean's three axioms. | Every theorem is about one node: P2 between nodes, P6 to P9 are not stated. A completed write is never lost. The ledger theorem treats a step as atomic; the record model covers a crash between write and send, joined by argument. Nothing about `chanfsm`, the driver, `chansig`, `pqsig`, SHRINCS or any signature scheme. Heights are natural numbers, so overflow is not modelled. | `make lean` |
| Lean 4, differential check against the Go code ([Lean project](https://github.com/Roasbeef/pq-lightning-channels/blob/main/docs/formal/lean/README.md)) | The ledger model agrees with the Go ledger on 1625 recorded calls (894 succeeding) from 30 channels of 60 actions, including unverified signatures, restarts and probes. | Testing, not proof. No table with a gap in its ids, and only the few heights a 60-action run reaches. | `make lean` |
| Replay bridge, model against code ([chanfsm](https://github.com/Roasbeef/pq-lightning-channels/blob/main/chanfsm/README.md)) | The P model's recorded traces replayed into the Go state machine: 4162 lines, 2066 inputs, 56 completed turns, no divergence. | Only the recorded honest traces. Three differences are mapped by design. | `make check` (`TestPModelBridge`) |
| Deterministic simulation and Go tests ([chanfsm](https://github.com/Roasbeef/pq-lightning-channels/blob/main/chanfsm/README.md)) | Two machines with real keys in all three signature modes, crashes at every write, failed writes and two byzantine events, with invariants checked after every step. One PQC run had 88 failed writes and took 76 of the 126 table entries. `TestTableConformance` takes every entry. Coverage: `chanfsm` 97.6%, `chansig` 95.7%, `ledger` 96.6%, `pqsig` 95.5%. A ledger mutation pass caught 49 of 50 mutants. | The mutation pass predates the latest rulings and was not rerun. The simulation uses tree depth 4 and does not model a lost write. | `make check` |

## pq-lightning-gossip

This repository has no Go code; it holds an analysis, a draft spec, a size
script and a Lean model of the message encodings
([README](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/README.md)).

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| Lean 4, proof ([Lean model](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/formal/lean/README.md)) | For each of the five messages of the draft spec, the decoder inverts the encoder within BOLT 1's 65,535-byte limit, the encoding is canonical (one accepted encoding per message, no trailing, missing, reordered or non-minimal field) and injective, and the length is a stated function of the fields. Counts of signature verifications per message are bounded: a `channel_announcement_2` costs at most 4 P-521 and 4 SHRINCS verifications in phase two before the cutover. Only Lean's three axioms. The model's choices yield seven proposed corrections to the spec. | Encodings only: no SHA-256, P-521 or SHRINCS, so nothing about signatures, node ids or the funding root. Where the spec left a decoding rule open the model chose one. The verification counts transcribe the spec's rules, not an implementation. Nothing bears on security. | `make lean` |
| Lean 4 `#guard`, size check ([Lean model](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/formal/lean/README.md#the-size-tables)) | Every size table the spec quotes is recomputed by encoding concrete messages and equals what `scripts/sizes.py` printed. No number differs. | The messages carry zero bytes for keys and signatures. Agreement with the script, not with an implementation. | `make lean` |
| Size script and doc check ([sizes script](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/wiki/implementation/sizes-script.md)) | The spec's size tables are exactly the output of `scripts/sizes.py`, and every relative link, wiki frontmatter and index entry is in place. | Arithmetic from field layouts, not measurement. No implementation and no test vectors. The [security properties](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/wiki/concepts/security-properties.md) are argued in prose. | `make check` |

## pq-bolt-noise

| Tool | What it shows | Limits | How to rerun |
|---|---|---|---|
| ProVerif 2.05, symbolic trace and equivalence ([model](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/formal/proverif/README.md)) | Under both KEM libraries: responder authentication after act two and initiator authentication at the first transport message as injective agreement, secrecy and forward secrecy of transport messages, and identity hiding of the initiator as observational equivalence. Forward secrecy of the responder's first flight is false without initiator authentication, a finding the spec now restricts. Four broken variants fail. Eight variants in all, 49 seconds on 2026-12-07. | Ideal primitives. One message each way, no key rotation. Static keys revealed only after all sessions, ephemeral keys never. Identity hiding is against an attacker without the responder's key. | `make proverif` |
| ProVerif 2.05, symbolic trace ([shared key](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/formal/proverif/shared-key/README.md)) | One static KEM key serves as a node's handshake key and its pq-sphinx onion key, with both protocols running in parallel. Every handshake and onion property comes out as in each protocol's own model, under both KEM libraries. Removing the key separation alone changes nothing, and neither does publishing the replay tag alone; both together break responder authentication and the secrecy of the initiator's message, so the joint model does find a cross-protocol attack when one exists. 554 seconds on 2026-12-08. | Ideal primitives: key reuse across ChaCha20 in the stream and in the AEAD is invisible. The computational joint statement, IND-CCA with both decapsulation oracles at once, is not made anywhere in the stack. Each node has one handshake role. Identity hiding and the onion's unlinkability were not rerun with a shared key. The forward secrecy model has no three-hop routes. | `make proverif-shared-key` |
| EasyCrypt, game-based proof ([handshake](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/formal/easycrypt/README.md)) | With one initiator and one responder session, against an adversary that controls the network and holds every key but the responder's static private key, the initiator's transport keys cannot be told from a fresh uniform pair at the moment it accepts (`initiator_key_secrecy`, and `_delta` with twice the KEM's failure probability). The bound has ten terms: for each of two modes, the KEM's IND-CCA advantage, one HKDF assumption keyed through its input keying material, and three multi-key PRF terms for HKDF keyed by its salt. A negative control and an honest-run acceptance lemma show the game is not vacuous. | Classical adversaries, one session each. Nothing about authentication, forward secrecy, the responder's keys or transport messages, which the responder may already have sent under these keys. Neither lemma covers the hybrid suites exactly, since the Go DHKEM's encapsulation can reject a seed. The multi-key PRF game is not reduced to a single-key one. Not linked to the Go code, and not composed with pq-sphinx's combiner proof. Needs Alt-Ergo. | `make easycrypt` |
| Lean 4, proof and check ([handshake model](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/formal/lean/README.md)) | The handshake's state is a type indexed by role and stage, so out-of-order calls do not type check. Proven: both ends agree on keys and transcript when the encapsulations round trip (with a hybrid form), the transcript binds the acts up to a named hash collision, an altered act is rejected unless a named collision or AEAD forgery occurs, and the nonce and rekey schedule (one key per 500 messages). The hash chain, key split and transport encryption, run on executable SHA-256, HKDF and ChaCha20-Poly1305, match `testdata/vectors.json` for three suites. | No security property, and no probability for the named events. The KEM is not run in Lean, so the act functions and the AEAD tags inside acts are tied to the Go code by reading only. The version bytes are not absorbed into the transcript. `writeMsg` does not refuse messages over 65,535 bytes. SEEC and key checks are not modelled. | `make lean` |
| Go tests, property tests and fuzzing ([handoff](https://github.com/Roasbeef/pq-bolt-noise/blob/main/docs/next.md)) | The handshake for all 14 schemes, bit-flip rejection including a rapid property test, BOLT 8's message encryption vectors, and self-generated vectors for three schemes. Removing each of 33 checks made a test fail except one. Coverage 99.7% of statements. `FuzzRecvActOne` and `FuzzRecvActFour` ran 30 seconds each with no failure. | The vectors are self-generated. Nothing about timing. | `make check`, `make fuzz` |

## What none of this shows

No scheme, packet format or protocol in the stack has a security proof. The
symbolic results assume ideal primitives and say nothing about a quantum
adversary or about ML-KEM or Kaiburr themselves. Every game-based result
(P9 and the one-hop bounds in pq-sphinx, the initiator key secrecy in
pq-bolt-noise) is for classical adversaries, about a model, and assumes the
security of the KEMs and of HMAC or HKDF; the pq-sphinx combiner result
covers many challenges under one key only in the non-adaptive game, and the
one-hop result covers one hop and one packet, not a route. The Lean and
protocol models are hand-written, so a change to the Go code can leave them
stale. What ties a model to the code mechanically: the Goose proofs, which
cover the codec, the filler and `Process` under named contracts but not
`NewPacket`; the Lean differential checks in pq-sphinx (packets and failure
messages) and pq-lightning-channels (the ledger); the Lean vector check in
pq-bolt-noise, which covers the key schedule and transport but not the act
functions; and the channels replay bridge. The model checks cover small
bounded instances. Timing, constant-time behaviour, dropping, delaying and
probing are outside every model, and no independent implementation has
consumed any repository's vectors.

## Not yet done

- **pq-sphinx.** The rest of step 4: the adaptive multi-challenge game and a
  multi-user notion, the hop games with many honest packets and composed
  into a route, the Diffie-Hellman KEM's own IND-CCA security, quantum
  adversaries, and a computational reduction for P5 and P6. Step 5: the
  replay log under crashes in TLA+ or P, waiting on an integration target.
  In Goose, translating `Params.Validate` (which, with the bound added for issue 11,
  would remove `hbound`), removing the array equality hypothesis, proving `NewPacketSpec`,
  and then `Router.Process` and the replay log. In the equivalence games, a
  second honest hop, XOR, frames of different lengths, routes over three
  hops, and the TI results for the three HMAC variants, which end without a
  trace. P11 and P12 are untested.
  For route blinding, spec text, and in the model the hybrid
  `DeriveKeyPair`, fallback to the node key, failure messages and a joint
  model of honest and adversarial recipients. Whether `DecryptError` should
  check the pad length. The NTT and ring multiplication in `PqKaiburr`.
- **pq-lightning-channels.** The MuSig2 half, whose nonce flow is argued and
  not model checked; the exit is the models catching a mutant that re-signs on
  retransmission. A rule for the end of the tree. Forwarding (P9) in the
  ledger and then the models. Liveness at two HTLC ids, not attempted. An
  independent review of `ledger/` and `pmodel/`. In Lean, any theorem about
  two nodes, a refinement proof joining the record model to the ledger
  model, and anything about `chanfsm`, the driver or the signers.
- **pq-lightning-gossip.** Test vectors for the node id and the root
  computation wait on the base layer's BIP text
  ([handoff](https://github.com/Roasbeef/pq-lightning-gossip/blob/main/docs/next.md)).
  The Lean model's seven proposed spec corrections are not yet applied to
  the spec. Signatures, node ids and the funding root are not modelled.
- **pq-bolt-noise.** Computationally: authentication and with it key
  secrecy across sessions, forward secrecy and the ephemeral KEM, more than
  one session, the hybrid suites exactly, and the multi-key PRF reduced to a
  single key. The joint computational statement for a static key shared
  with the onion, and identity hiding and unlinkability rerun with a shared
  key. In Lean, running the KEM so the act functions are checked against
  the vectors. Whether the Post Quantum Noise proof carries over to the
  spec's departures from the paper is unchecked; the EasyCrypt README lists
  twelve departures and says which a proof would have to treat.
