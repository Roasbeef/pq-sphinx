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

## The check against the Go code

`PqSphinxVectors/Check.lean` runs the model on what the Go code did and fails
the build if any `#guard` fails. The data is `PqSphinxVectors/Data.lean`,
written by `gen/` (`make lean-vectors`), which builds routes with `NewPacket`,
walks them hop by hop with `DecodePacket` and `Process`, and records every
packet. `make lean` regenerates it and fails if the committed file differs, so
a change to the packet code that moves a byte shows up as stale data. The
generator is deterministic: every key, payload, associated data and random
read comes from a SHAKE-256 stream seeded by the route's name.

### What is compared

The generator's summary line, on 2026-12-08:

```text
vectors: 4 routes; corpus: 38 routes; hops over both: 327; peel cases: 39 (9 accepted, 30 rejected); refused routes: 5
```

| Data | Count | What the model must do |
|---|---:|---|
| Routes of `testdata/vectors.json`, rebuilt and checked byte for byte against the file | 4 | Reproduce every hop's packet by `wrap`, the filler, every `peel`, and `deliver`. |
| Corpus routes | 38 | The same. |
| Hops over both, each a packet wrapped and a packet peeled | 327 | |
| Single packets `Process` accepted (4 final, 5 forwarding) | 9 | `peel` accepts with the same payload and next packet. |
| Single packets `Process` rejected (13 `ErrFrame`, 12 `ErrHMAC`, 4 `ErrPacketSize`, 1 `ErrVersion`) | 30 | `peel` rejects, and the first of its tests to fail names the same class. |
| Routes `NewPacket` refused with `ErrRoute` | 5 | `wrap` returns `none`. |

The corpus has every hop count from 1 to 20 on DHKEM-secp256k1 with the
routing info `NewParams` gives for 20 hops (3,267 bytes), 99-byte payloads,
the 20-hop route filling it exactly; the same 20 hops one byte short; 50 empty
payloads, the most hops that routing info holds, filling it exactly; single
hops with payloads of 0, 1, 252, 253 and 254 bytes; a route mixing those
lengths at forwarding hops, once filling the routing info and once a byte
short; the largest routing info a packet with a 33-byte ciphertext can have
(65,467 bytes), carrying payloads of 60,000 and 5,364 bytes, and separately
the largest payload any packet can carry, 65,432 bytes; and routes on
ML-KEM-512, ML-KEM-1024, Kaiburr-1792, DHKEM-secp384k1, DHKEM-P521 and two
ML-KEM-1024 hybrids. With the four vector routes that is ten schemes, and
`Check.lean` states each of these properties as its own `#guard`, so a
generator change that drops one fails the build.

The single packets share one hop (DHKEM-secp256k1, 400 bytes of routing
info). Some are the honest packet altered in transit: the version byte, three
ciphertext bytes, four routing-info bytes, two HMAC bytes, the associated data
(altered and empty), an all-zero HMAC, and the ciphertext or routing info a
byte short or long. The rest are what a faulty sender could build, with a
valid HMAC, so `Process` reaches the frame parser: a payload at the first
bound and one byte past it, a forwarding frame ending exactly at `R` and one
byte past it, minimal prefixes on each side of 253, non-minimal three-, five-
and nine-byte prefixes, minimal five- and nine-byte prefixes up to `2^64 - 1`,
a zero next HMAC with a next ciphertext after it (final, in both), next HMACs
zero but for one byte (forwarding, in both), and an empty forwarding payload.

### Holes closed

**The HMAC is computed.** `PqSphinxHarness/Sha256.lean` is SHA-256 and
HMAC-SHA256 in about 100 lines of code with no dependencies, checked by 13 known
answers: the three FIPS 180-2 examples and the million-`a` message, six
lengths on each side of the padding boundaries, and RFC 4231 cases 1, 2 and 6.
Each hop's MAC is HMAC-SHA256 under the `mu` key derived from the hop's shared
secret, over the version byte, the ciphertext, the routing info and the
associated data. Every packet the model builds or peels is compared with its
HMAC, so the check now covers what the Go HMAC covers and in what order.

**The padding is Go's.** The generator wraps the random source and keeps what
`NewPacket` read; it checks that the read was one encapsulation seed per hop
followed by `R` bytes, and passes those `R` bytes to `wrap`. The final hop's
routing info is then computed in full. Padding bytes that a full route shifts
out of the routing info never reach the wire, so they are not checked by
anything; altering one of them changes nothing, which was tried.

**The longer BigSize forms meet Go output.** Payloads of 253, 254, 5,364,
60,000 and 65,432 bytes exercise the three-byte form in packets Go built. No
packet `Params.Validate` accepts can carry a payload over 65,535 bytes, since
it caps a packet at 65,533 bytes, so the five- and nine-byte forms appear only
in the single packets, where `Process` and `peel` both reject them: as
non-minimal, or as overrunning the routing info.

**The sample.** From four routes and 8 hops to 42 routes and 327 hops, plus
the 39 single packets and 5 refused routes.

### Holes left

The keystream is supplied: the generator derives the `rho` key and writes the
ChaCha20 bytes each hop reads, and positions past them read as zero, so a
model that read further than Go would fail. ChaCha20 is not in Lean. The
shared secret is supplied too: it is the secret `Process` returned, and
decapsulation is not modelled. Where a single packet alters the ciphertext,
`Process` decapsulates to another secret and fails the HMAC, while the model
keeps the honest secret and fails the HMAC because the ciphertext it covers
changed; both reject, for that one different reason. The version check is
not in `peel`; `classify` states it, and the case with an altered version
byte also requires `peel` to reject, which it does because the HMAC covers
the version. The refused routes test only the route-length check, since
`NewPacket` rejects them before any key is used. The 9 accepted single packets
and the 327 hops are positive agreement; none of this is a proof that the
model and the Go code agree on inputs not in the data.

### Showing the check is not vacuous

On a scratch copy of this directory, one byte or field of `Data.lean` was
altered at a time and `lake build` run. Each of these failed the build at the
`#guard` named: a payload byte of the mixed route, a routing-info byte of hop
5 of the ten-hop route, the ciphertext of its hop 6 (which hop 5's frame
carries), a keystream byte of its hop 3 inside `R`, a keystream byte past `R`
at a forwarding hop of the twenty-hop route, a shared-secret byte, an
associated-data byte, a recorded HMAC byte, and a payload byte of the largest
route, all at `corpus.all routeMatches`; the first routing-info byte of the
first vector, at `vectors.all routeMatches`; the surviving padding byte of a
route one byte short of full; a single packet's verdict changed from
`ErrFrame` to `ErrHMAC`, another's from `forward` to `final`, an accepted
packet's payload byte, and a forwarded packet's routing-info byte, all at
`peelCases.all caseMatches`; and a refused route's verdict, at the refused
check. One SHA-256 known answer altered fails its own `#guard`, and one word
of the initial hash state altered fails all 13. A padding byte of the
twenty-hop route, which fills the routing info, did not fail the build, as
expected: that byte is shifted out.

### Build time

The comparisons live in their own library, `PqSphinxHarness`, which
`lakefile.toml` precompiles together with `PqSphinx`, so the model runs as
native code. The first version of this check had not finished after several
minutes. Most of that was a keystream closure the compiler eta-expanded, so
that every stream byte read converted the whole recorded list to an array:
with the model native, wrapping the twenty-hop route took 4.1 s with that
closure and 10 ms without it. `arrayStream` now takes the array as an
argument. Measured
on 2026-12-08 on a machine shared with other builds: before this change, a
rebuild of the old vector check took 7.1 s and a clean `lake build` of the
whole project 8.2 s; after it, `Check.lean` builds in 1.5 s, `Data.lean`
(about 6.2 MB) in 0.5 s, and a clean `lake build` takes 8.4 s.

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
