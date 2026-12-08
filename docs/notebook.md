# Lab notebook

Append-only. One entry per body of work: what was believed going in, what
was measured, and what changed as a result.

---

## 2026-12-05: first implementation

### Going in

The Delving Bitcoin post said KEM Sphinx is BOLT 4 with a ciphertext where
the ephemeral key was, and that Stainton had "mostly worked everything
out". The plan was to transcribe his algorithms.

### What the sources actually say

Stainton's paper gives the header construction and unwrap in pseudocode, a
hybrid combiner and a DH-to-KEM adapter. Its security section is one
sentence of placeholder and its proof appendices are headings. So the
construction is specified and its security is not argued anywhere.

His format is for a mix net: fixed-size per-hop command slots and a
separate payload under a wide-block cipher. BOLT 4 has neither. The
adaptation is therefore a design, small but real: variable frames, the
ciphertext as a frame field, the final frame without one.

Kaiburr turned out to be ML-KEM with a higher module rank, a different
noise sampler and no ciphertext compression. Its interface is unchanged,
which settled what "easy to swap" requires: an interface over sizes and
three operations, nothing more.

### Measured

The packet geometry reproduces the post's table exactly: `N * (C + 132) +
33` bytes for all eighteen cells (`TestPacketSizesMatchPost`).

`cmd/onionsize` then showed something the post did not: Kaiburr-1792 fits
20 hops inside one 65,535-byte Lightning message, alone (64,113 bytes) or
hybridized with secp384k1 (65,073 bytes, 376 to spare next to the rest of
`update_add_htlc`). Kaiburr-4608 fits 8 hops. So the message size limit,
not the scheme, bounds how much margin can be bought, and the trade is
margin against route length.

circl and `crypto/mlkem` agree on ML-KEM-768 and 1024: same seed, same
public key, and each decapsulates the other's ciphertexts, over 20 random
seeds.

### Changed along the way

Processing was first sketched as BOLT 4 does it: append `R` zero bytes,
decrypt `2R`, shift. Keeping the ChaCha20 cipher after decrypting `R` bytes
and drawing only the frame's length more gives the same bytes with no
second buffer.

### Not done

No Kaiburr implementation, no proofs, no benchmarks, no route blinding. See
`docs/next.md`.

---

## 2026-12-05: review pass

### Going in

The first implementation passed its own tests. The belief was that the
filler, the frame bounds and the composite KEMs were right, and that the
spec said what the code did.

### What an independent read found

No flaw in the filler, the combiner, the KDF or the ciphertext binding. Two
code defects and a list of places where the spec and the code had drifted.

The frame bounds check in `Process` subtracted from the routing-info size as
an unsigned value. For a routing-info size under 41 bytes, which
`Validate` then allowed, the subtraction wrapped and a crafted length passed.
No real suite is that small, so this was latent. `Validate` now refuses
anything under `9 + HMACSize` and `Process` calls it.

`DecryptError` dropped the origin index when a hop's HMAC verified but the
length field inside was wrong. The sender had proof of who sent the bad
failure and threw it away. It now returns the index with the error.

The HMAC did not cover the version byte. With one key serving two suites of
the same sizes, a packet could be relabelled. The HMAC now covers it and the
spec requires one key per suite. This changed bytes on the wire, so the
vectors were regenerated on purpose.

### Measured

The failure path now reproduces the "Returning Errors" vector from BOLT 4
byte for byte, at all five hops. The first attempt at that test failed: the
field copied out of BOLT 4 was message, pad length and padding together, and
the test fed all of it in as the message. The fixture now carries the
320-byte message and the 704-byte pad length separately.

`make check` passed with 92.4% and 90.8% coverage, and 93.3% for the root
package after the direct `Process` tests below were added. `FuzzProcess` ran 85,599
executions and `FuzzFrame` 890,332 in 20 seconds each with no finding.

Mutation by hand, 24 sites. Twenty-one were killed on the first run. Two
survived because `Process`'s own version and size checks were reached only
through `DecodePacket`; a direct test now kills them. One survivor remains:
dropping the "first match wins" condition in `DecryptError`, which differs
only if two hops' HMACs both verify.

### The security model

The owner asked that the ProVerif work start from the Sphinx paper's own
model. Reading it changed the plan in three ways. "Integrity" there is a
bound on path length, not unforgeability, so the plan gained P11 and P12.
The 2020 corrections replace the four properties with layer unlinkability
and tail indistinguishability, which are now the targets. And the two
repairs that paper prescribes for Sphinx, random padding and per-hop
integrity of everything a hop forwards, are already in this format, the
second as a side effect of Lightning keeping payloads in the routing block.

### Not done

Camenisch and Lysyanskaya 2005 and Appendix E of the 2020 paper were not
read first-hand. No model exists.

---

## 2026-12-05: Lean model of the packet algebra

### Going in

The plan expected P2 to be the hard proof, because the filler is where the
variable frame lengths and the missing final ciphertext meet, and expected
to need the frame parser for it.

### What happened

P2 turned out to need no parser at all. The whole argument is one
invariant: the routing info hop `i` receives ends in the filler of hops
`0..i-1`. It goes through by induction from the final hop backwards, with
XOR cancellation as the only algebra, and the forwarding step follows from
it. The parser enters only in P1, through one codec law.

Writing P1 surfaced a hypothesis the tests never state: every forwarding
hop's HMAC must be nonzero, since `Process` treats a zero `next_hmac` as
the end of the route. The chance is `2^-256` per hop, so it is not a bug,
but it is an assumption of correctness and is now written down.

The first statement of that hypothesis was wrong in a way worth recording:
it said the MAC is nonzero on every input, which no real HMAC satisfies,
since some input almost certainly maps to zero. The independent review
caught it. The proof only ever used the tags of the packet being built, so
the hypothesis now says exactly that, and the `2^-256` argument applies to
it. The same review found no place where the model and the Go disagree.

The model checks out against all three committed vectors with the real
ChaCha20 streams, but two inputs come from the vectors rather than being
computed: the HMAC, which the model treats as opaque, and the padding,
which comes from a SHAKE-256 stream the model does not reproduce. Hops
before the last are computed in full.

Core Lean 4.36 with `omega` was enough; Mathlib was not needed. The `set`
and `conv_lhs` tactics are Mathlib's and are not available.

### Not done

The model is not extracted from the Go code, and the failure path is not
modelled.

## 2026-12-07: a DHKEM over P-521

### Going in

The `dhGroup` interface was expected to take a third curve with no change
to `dhkem`, and the standard library's `crypto/ecdh` was expected to cover
everything but point compression.

### What happened

Both held. Two things were not obvious from the start. The seed rule the
other curves use, reading the seed as the scalar and rejecting it if it is
not below the order, fails for P-521: its 66-byte seed carries seven bits
more than the order, so about 127 of every 128 uniform seeds would be
rejected. Clearing those seven bits keeps the rule and the rejection bound.
And because the Diffie-Hellman value is an x-coordinate, a wrong parity bit
in a compressed public key passes every round trip; only a comparison with
an independent compressor (`TestP521CompressedEncoding`) catches it. A hand
mutation confirmed that.

RFC 5903's 521-bit vector matched on the first run, both public keys and
the shared x-coordinate. The Delving post was read through the site's JSON
endpoint on 2026-12-07; it gives no point encoding.

### Measured

One pass of `go test ./kem -run xxx -bench` with `-count 1`, on the
development machine (darwin/arm64, Go 1.27.3), not the benchmark host and
not idle-checked: DHKEM-P521 `Decapsulate` 884,269 ns/op and `Encapsulate`
1,091,851 ns/op, against 79,609 and 107,237 for DHKEM-secp256k1 in the same
pass. So a P-521 decapsulation costs about eleven times a secp256k1 one
here. Part of that is avoidable: `p521Group.dh` builds an `ecdh.PrivateKey`
from the scalar on every call, which computes the public key again. Not
changed, since nothing yet depends on the speed.

### Not done

No benchmark of the P-521 schemes was recorded on the benchmark host. `make lean` was run after
this entry was first written and passed on the regenerated vector data. No timing measurement of `crypto/ecdh`.
