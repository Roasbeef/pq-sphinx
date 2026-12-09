# Lean model of the packet algebra

Step 1 of the [formal plan](../plan.md): a hand-written Lean 4 model of the
byte-level parts of the packet code, and machine-checked proofs of the three
functional properties P1, P2 and P3. These are statements about bytes lining
up. They say nothing about secrecy, unlinkability or forgery, and nothing
here is a proof that the scheme is secure.

## Building

```bash
make lean
```

That checks that the extracted vector data is current, then runs
`lake build` in this directory. It needs `elan`; the toolchain is pinned in
`lean-toolchain` (v4.36.0) and there are no dependencies, Mathlib included.
`make check` does not run it. After `testdata/vectors.json` changes, run
`make lean-vectors` to regenerate `PqSphinxVectors/Data.lean`.

## What is modelled

| Lean | Go | Notes |
|---|---|---|
| `frameLen`, `frame`, `routeLen` | `frameSize`, the frame assembly in `NewPacket`, the route length check | The final frame omits the ciphertext. |
| `filler`, `fillerStep` | `generateFiller` | A left fold over every hop but the last, as the Go loop runs. |
| `wrapAux`, `wrap` | the wrap loop of `NewPacket` | Shift right and truncate, XOR, splice the filler at the final hop, MAC. `wrap` rejects a route longer than `R` and padding of the wrong length. |
| `peel` | `Process` after decapsulation | Size checks, MAC comparison, frame parse, both bounds checks, the zero `next_hmac` test, and the forwarding shift-and-extend. `nextRi_eq_go` shows its next routing info equals the Go form. |
| `KEM`, `CorrectKEM` | `kem.Scheme` | Seeded key derivation, encapsulation and decapsulation, with `none` for an error. The ciphertext-size law is a field of the structure. |
| `hybrid`, `splitKey` | `kem.NewHybrid`, `hybrid.combine` | Concatenated keys, seeds and ciphertexts, with the combiner as a parameter. `splitKey` is the split-key PRF over an abstract PRF. |
| `newPacket`, `process` | `NewPacket`, `Process` | Encapsulation followed by the wrap, and decapsulation followed by `peel`, over an abstract key schedule. |
| `bigSizeEnc`, `bigSizeDec`, `bigSizeLen` | `appendBigSize`, `readBigSize`, `bigSizeLen` | Including the rejection of short and non-minimal encodings. |

Files: `PqSphinx/Bytes.lean` (byte strings and XOR), `LenCodec.lean`
(the length prefix), `Model.lean` (the definitions above), `Filler.lean`
(P2), `RoundTrip.lean` (P1), `Safety.lean` (P3), `Kem.lean` (the KEM
structure and the hybrid), `KemPacket.lean` (P1 over a KEM),
`KemDH.lean` (a Diffie-Hellman KEM over an abstract group),
`KemExample.lean` (a toy instance and the axiom report).

## What is abstracted

- **Keystreams.** Each hop's stream is an arbitrary function `Nat -> UInt8`,
  so the theorems hold for any stream cipher, not only ChaCha20.
- **The HMAC.** Each hop's MAC is an arbitrary function of the ciphertext and
  the routing info. The version byte and the associated data are folded into
  it. The theorems use only its output length and, in P1, that the tags the
  wrap embeds as `next_hmac` are not all zero.
- **The KEM and key derivation.** In `Model.lean` each hop is handed its
  ciphertext, keystream and MAC, and the model starts where decapsulation
  has produced the right secret. `KemPacket.lean` removes that assumption
  for P1: see the section on the KEM below. The key schedule, from shared
  secret to keystream and MAC, stays an arbitrary pair of functions.
- **The version byte.** `Process` checks it against a constant before
  anything modelled here runs.
- **The length prefix.** The packet theorems are stated over any
  `LenCodec` that satisfies `LenCodec.Lawful` (decoding an encoded value
  returns it, whatever follows). `bigSize_lawful` proves the BigSize codec
  satisfies it, so the theorems hold for the real codec.
- **The HMAC size** is a parameter `H`, 32 in the Go code.

## What is proven

Every theorem below is checked by `lake build` with no `sorry`, and depends
only on Lean's standard axioms (`propext`, `Classical.choice`,
`Quot.sound`), as `#print axioms` reports.

| Property | Theorems | Statement |
|---|---|---|
| P1 | `peel_wrapAux_forward`, `peel_wrapAux_final`, `deliver_wrap` | The packet the wrap builds for a hop peels, under that hop's keystream and MAC, into its payload and exactly the packet built for the next hop, or into its payload alone at the last hop. Peeling hop by hop delivers every payload in order. |
| P2 | `tail_wrapAux`, `fwdRi_wrapAux`, `filler_correct`, `forwardThrough_wrap` | At every hop the routing info ends in the filler of the hops before it. After every forwarding hop, the final hop's routing info ends in exactly the filler the origin computed. This holds for every combination of frame lengths that fits in `R`, and the parser-free form (`filler_correct`) needs nothing of the codec or the MAC beyond its length. |
| P3 | `peel_safe` | On any packet, keystream, MAC and codec, `peel` either fails or returns a payload that is the slice its frame names, with the frame ending inside the routing info, and a forwarded packet whose sizes pass the next hop's checks. |
| P1 over a KEM | `deliverKEM_newPacket`, `deliverKEM_newPacket_correct` | For any `KEM`, if `newPacket` accepts a route and each hop's encapsulation round trips under that hop's secret key, processing hop by hop delivers every payload in order. For a `CorrectKEM` with derived keys the round trip is a law and the hypothesis goes away. |
| Diffie-Hellman KEM | `dhkem` | Hashed ElGamal over any `DHGroup` is a `CorrectKEM`. |
| Hybrid | `hybrid_roundTrips`, `hybridCorrect` | If each half round trips on its share of the seed, the hybrid round trips, for any combiner. The hybrid of two perfectly correct KEMs is perfectly correct, and so is any nesting of them. |
| Codec | `bigSize_lawful`, `length_bigSizeEnc` | BigSize decodes what it encodes for every value below `2^64`, and an encoding is `bigSizeLen` bytes. |

The hypotheses are stated on each theorem: `WellSized` (ciphertexts are `C`
bytes and MACs `H` bytes), `R < 2^64`, a lawful codec, and for P1
`TagsNonzero`: the HMAC of the packet built for each hop after the first is
not all zero. That last one is a real property of the format, not of the
model: `Process` treats a zero `next_hmac` as the end of the route, so a
forwarding hop whose tag came out zero would be taken for the final hop. The
hypothesis is about the tags of the one packet built, not about the MAC on
every input (HMAC-SHA256 almost certainly outputs zero on some input), so it
is the event a probability argument bounds: about `2^-256` per forwarding
hop under a key the attacker does not know.

P3 is stated as arithmetic, because Lean's list operations cannot fault: the
frame end never passes `R`, so every slice expression in `Process` is in
bounds. It depends on both of `peel`'s bounds checks; deleting either one
makes the proof fail, which was tried. `peel` writes the first check without
subtraction; `boundsCheck_eq_go` proves it rejects exactly the lengths the Go
check `payloadLen > riSize-lenSize-HMACSize` rejects, using
`bigSizeDec_consumed_le` (a BigSize prefix is at most 9 bytes) and the
41-byte floor `Params.Validate` enforces. For a codec other than BigSize, P3
is a statement about the model's check only.

## The KEM as a structure with laws

`Kem.lean` defines `KEM`, the counterpart of the Go interface `kem.Scheme`.
A Go interface lists operations and sizes. A Lean structure can also carry
proofs as fields, and `KEM` has one: `encaps_ct`, which says every
ciphertext has the scheme's size. An implementation whose ciphertexts vary
in length cannot be given the type `KEM`. The hybrid's decapsulation splits
the joint ciphertext at the first scheme's size, and that law is what makes
the split land between the halves.

Correctness is a second structure, `CorrectKEM`, which extends `KEM` with
the law that decapsulation inverts encapsulation for every derived key pair
and every seed. It is separate for a reason found while writing it. ML-KEM
and Kaiburr are specified with a nonzero decapsulation failure rate: FIPS
203 gives about `2^-164.8` for ML-KEM-768, a figure quoted here from memory
of its Table 1, and the Kaiburr authors' bounds are on
[the Kaiburr page](../../wiki/schemes/kaiburr.md). No proof of the `correct`
field is known for them, so they are not offered as `CorrectKEM` values, and
a theorem stated only over `CorrectKEM` would not cover the suites this
repository implements. The
general theorem, `deliverKEM_newPacket`, is therefore stated over a plain
`KEM` with a hypothesis, `RoundTripsAll`, that each hop's encapsulation on
this route round trips. That is the event a probability argument bounds,
in the same way as `TagsNonzero`.

`KemDH.lean` proves that a Diffie-Hellman KEM is perfectly correct. `dhkem`
is hashed ElGamal over a `DHGroup`, a structure whose laws are that points
encode to a fixed length, decode back, and that Diffie-Hellman commutes. It
is a `CorrectKEM`, so it gets the unconditional form,
`deliverKEM_newPacket_correct`. The group is the assumption: no curve is
formalized, and that secp256k1, secp384k1 and P-521 satisfy `DHGroup` is
the group law taken as given.

Every hybrid the Go code defines pairs a Diffie-Hellman KEM with ML-KEM.
None of them is a `CorrectKEM`, so they are covered by `hybrid_roundTrips`
and the conditional theorem. `hybridCorrect` applies to a hybrid of two
Diffie-Hellman KEMs, which the Go code does not define.

`hybrid A B comb` builds a `KEM` from two, with the combiner as a
parameter. The correctness theorems hold for every combiner, which is a
statement about what correctness does not depend on: the choice between the
split-key PRF and a single hash is a security question and none of these
theorems bears on it. `hybridCorrect` returns a `CorrectKEM`, so it can be
applied to its own result, and a three-way hybrid by nesting is correct
with no further proof.

`KemExample.lean` shows the laws are satisfiable. `padKEM` is a one-time
pad with no security, built as a `CorrectKEM`, and `#guard` commands run a
nested three-way hybrid of it with the split-key combiner: the round trip
holds by evaluation, a ciphertext altered in either half gives a different
secret, and a ciphertext of the wrong length is rejected. Two more build a
three-hop packet over a hybrid and deliver its payloads, and show that with
a MAC that is always zero delivery fails, so the tag hypothesis is a real
condition.

Not done here: no Go scheme is shown to be an instance of `KEM`, so the
link from `kem/dhkem.go` or `kem/lattice.go` to these theorems is by
reading. The model does not include public key parsing, parameter
validation, the replay tag, or which error a failure returns; the header of
`KemPacket.lean` lists what it leaves out. And none of this
is about security: that a hybrid stays IND-CCA2 when one half is broken is
a statement about probabilistic adversaries, which a structure field does
not express.

## The check against the test vectors

`PqSphinxVectors/Check.lean` runs the model on every route in
`testdata/vectors.json`, with the real ChaCha20 keystreams and the BigSize
codec, and fails the build if any `#guard` fails. The fourth route, a
DHKEM-P521+ML-KEM-768 hybrid, was added on 2026-12-07 and `Data.lean`
regenerated with `make lean-vectors`; `make lean` was run after that and
passed on all four routes. It checks that the wrap
reproduces every hop's packet, that the filler equals the tail of the final
hop's routing info, that peeling each recorded packet gives the recorded
payload and the next recorded packet, and that delivering the first packet
yields every payload.

`gen/main.go` extracts the data. It derives each hop's `rho` stream from
the shared secret in the vector, re-implementing `deriveKey` rather than
calling the unexported helper.

Two inputs are not computed from first principles. Each hop's MAC is the
constant HMAC recorded in its packet, so the check says nothing about what
the HMAC covers. And the padding, which the Go code draws from a seeded
SHAKE-256 stream, is recovered from the final hop's packet, so the padding
region of the final hop's routing info agrees by construction. Each built
packet's own ciphertext and HMAC fields also agree by construction. What is
computed is every routing info, including the next ciphertext and next HMAC
inside each frame, and all of every earlier hop's routing info.

The vectors' payloads are all under 253 bytes, so only the one-byte BigSize
form is checked against Go output; the three longer forms rest on
`bigSize_lawful` alone. The single-hop route has an empty filler.
Corrupting one recorded byte of the first hop's routing info, or one stream
byte past `R`, fails the build.

## Shape, for later proofs about the Go code

The definitions are plain functions over `List UInt8` with no proof-specific
encoding, and the toolchain is pinned to v4.36.0, the version Perennial's
Lean 4 branch uses. The intent is that a later goose translation of
`generateFiller` and `Process` can be given Hoare triples stated against
`filler` and `peel`, so that P1 to P3 transfer to the Go code. Nothing of
that has been tried.

## The lattice KEM model

The same lake project holds a second, separate library, `PqKaiburr`: a
model of the field arithmetic, compression, noise sampling and bit packing
in `kem/lattice.go`, with proofs that they compute the FIPS 203 and Kaiburr
formulas. `make lean` builds it too. It is described in
[PqKaiburr/README.md](PqKaiburr/README.md). It shares nothing with the
packet model and changes nothing it proves.

## Not done

- The model is a transcription, not an extraction. Nothing connects it to the
  Go source mechanically, so a later change to `packet.go` or `process.go`
  can leave it stale; the vector check catches some of that.
- The failure path (`EncryptError`, `WrapError`, `DecryptError`) is not
  modelled.
- `DecodePacket` and the version check are not modelled.
- No Go KEM is proven to be an instance of `KEM`, and the decapsulation
  failure probability of the lattice schemes is not modelled.
- Nothing about an adversary is modelled. That is steps 2 to 4 of the plan.
