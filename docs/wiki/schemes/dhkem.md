---
title: Diffie-Hellman KEMs
type: scheme
updated: 2026-12-09
sources: [kem/dhkem.go, kem/kem_test.go, kem/p521_test.go, go.mod, docs/adr/007-p521-dhkem.md, docs/adr/008-secp512k1-dhkem.md]
---

# Diffie-Hellman KEMs

Four schemes wrap an elliptic-curve Diffie-Hellman exchange as a KEM:
`DHKEMSecp256k1`, `DHKEMSecp384k1`, `DHKEMSecp512k1` and `DHKEMP521`. None is post-quantum. They exist to
be the classical half of a [hybrid](hybrids.md), so that a hybrid stays
secure against a classical attacker if its lattice half breaks.

The construction, hashed ElGamal, is described on the
[hybrid KEMs](../concepts/hybrid-kems.md) page. This page covers the four
groups.

## The four groups

| | DHKEM-secp256k1 | DHKEM-secp384k1 | DHKEM-secp512k1 | DHKEM-P521 |
|---|---|---|---|---|
| Curve | secp256k1 | [secp384k1](../sources/secp384k1-repo.md) | secp512k1, the 512-bit curve of the [finneycurves](https://github.com/roasbeef/finneycurves) repository | NIST P-521 (secp521r1) |
| Library | `decred/dcrd/dcrec/secp256k1/v4` v4.4.1 | `roasbeef/secp384k1` at commit `9c16770` | `roasbeef/finneycurves`, package `secp512k1`, at commit `41a059d` | Go standard library, `crypto/ecdh` and `crypto/elliptic` |
| Point encoding | 33 bytes, compressed | 48 bytes, x-only | 64 bytes, x-only | 67 bytes, compressed |
| Public key and ciphertext | 33 bytes | 48 bytes | 64 bytes | 67 bytes |
| Key seed and encapsulation seed | 32 bytes | 48 bytes | 64 bytes | 66 bytes |
| Constant-time claim | none | none, documented variable time | none | stated by the stdlib backend, not measured |

Public key and ciphertext sizes are pinned by `TestWireSizes`. Seed sizes are
read from the code. Library versions are from `go.mod`.

All four groups sit behind `dhGroup`, a five-method interface private to the
package: a name, two sizes, `basePoint` to get a public point from a scalar,
and `dh` to multiply a point by a scalar and return the x-coordinate.

## Scalars

A seed is used directly as a big-endian private scalar. Zero and any value
not below the group order are rejected with `ErrSeed`, the error for a seed
of the wrong length or one that encodes a value the scheme cannot use. For a
uniform seed
the code comment puts that probability below `2^-127` on every curve, so
`GenerateKey` treats it as an error and does not retry.
`TestDHKEMRejectsInvalidPoints` checks the all-zero and all-ones seeds.
For secp512k1 the group order is 512 bits and `2^512` minus it is 257 bits,
so a uniform 64-byte seed is out of range with probability about `2^-255`,
inside that bound. The order and that difference are from the finneycurves
repository's documentation, not recomputed here.

P-521 is the exception to using the seed directly. Its order is just below
`2^521`, so a 66-byte seed has seven bits more than a scalar needs, and
about 127 of every 128 uniform seeds would be out of range. `p521Group`
clears those seven high bits first. After the mask the code comment puts
the rejection probability below `2^-260`. `TestP521ScalarMask` checks that
a seed with the high bits set gives the same key and ciphertext as the
masked seed, and that the group order itself is still rejected.

## Point validation

A public key or ciphertext that does not decode to a curve point is refused.
`ParsePublicKey` validates by running `dh` with the scalar one, which is the
cheapest way through the `dhGroup` interface. It checks the length first,
so only the scheme's own encoding is accepted: `TestDHKEMRejectsInvalidPoints`
appends 32 bytes to a valid key and requires `ErrPublicKey`, which for
secp256k1 is a 65-byte input, the length of an uncompressed point.
`Decapsulate` returns `ErrCiphertext` for a bad point. The test uses the all-zero encoding, which
is invalid on secp256k1, secp384k1 and secp512k1: zero is not a compressed-point prefix, and x = 0
would need a square root of 7, which none of the three fields has according to the test
comment. For P-521 the zero prefix alone rejects it.

## The x-only encoding on secp384k1 and secp512k1

A 48-byte x-coordinate names a point up to sign. `secp384k1Group.dh` lifts it
to the point with even y and multiplies. The x-coordinate of a scalar
multiple is the same for a point and its negation, so the Diffie-Hellman
value does not depend on which one was meant. The code comment also notes
that the group has prime order and cofactor one, so a nonzero scalar times a
valid point is never the point at infinity.

`secp512k1Group` does the same with a 64-byte x-coordinate: `dh` lifts it
with `LiftX` to the point with even y, rejects an x-coordinate that is not
below the field prime or has no point, and carries the same prime-order,
cofactor-one comment. The x-only scalar multiplication argument is the same.

On secp256k1 the 33-byte encoding carries the sign. Flipping the sign byte of
a ciphertext leaves the Diffie-Hellman x-coordinate unchanged but changes the
ciphertext, and the KDF hashes the ciphertext, so the secret differs.
`TestCiphertextBinding` covers that byte.

## P-521 points

P-521 points use the 67-byte compressed SEC 1 form: `0x02` or `0x03` for the
parity of y, then the 66-byte x-coordinate. `crypto/ecdh` reads only the
133-byte uncompressed form, so `p521Group` decompresses a point with
`elliptic.UnmarshalCompressed` and re-encodes it before handing it to
`crypto/ecdh`. The x-only form secp384k1 uses would be a byte shorter, but
neither stdlib package parses it; [ADR-007](../../adr/007-p521-dhkem.md)
records the choice.

`TestP521RejectsInvalidPoints` checks four rejections, each as a public key
and as a ciphertext: the uncompressed prefix `0x04`, a zero prefix, an
x-coordinate equal to the field prime, and an x-coordinate with no point on
the curve (the test finds the smallest such x). It also checks that the
133-byte uncompressed key `crypto/ecdh` would accept is refused.

Because the Diffie-Hellman value is an x-coordinate, a wrong parity bit in
an encoded public key would survive every round trip. `TestP521CompressedEncoding`
compares 32 derived keys with the standard library's own compressor and
requires both parities to occur. `TestP521KnownAnswer` reproduces the
521-bit test vector of RFC 5903, section 8.3: both public keys and the
shared x-coordinate. That checks the group; the KDF on top has no outside
vector, as for the other two curves.

## Warnings

The secp256k1, secp384k1 and secp512k1 schemes are not constant time.

secp384k1 is experimental. The source comment on `DHKEMSecp384k1` says the
curve implementation "has had no outside review, and its variable-base scalar
multiplication is not constant time". The secp384k1 package documents
`ScalarMult` as variable time. Decapsulation multiplies an attacker-supplied
point by the long-term private scalar with that routine, which is the textbook
setting for a timing attack. The secp384k1 README says not to use the curve
for real keys.

secp512k1 is experimental in the same way. The source comment on
`DHKEMSecp512k1` says the same cautions apply as for secp384k1: the curve
implementation is experimental, has had no outside review, and its
variable-base scalar multiplication makes no constant-time claim here. The
finneycurves repository calls the curve a candidate. It states that the
curve parameters are proven in Lean and checked by a script; that is its
statement, not something checked here, and it is not a security proof of
this scheme. The group has no known-answer test against an outside source.
The generic round-trip and rejection tests cover it.

The secp256k1 scheme is not constant time either. Its `dh` calls
`secp256k1.GenerateSharedSecret`, the library's ECDH routine, with the
long-term private scalar, and that routine makes no constant-time claim.
This is the specification's statement under side channels. The library's
documentation was not reread for this page, and nothing here has been
measured.

The P-521 scheme does every operation on a scalar through `crypto/ecdh`.
The package comment of its backend, `crypto/internal/fips140/nistec`, says
its APIs are constant time. That was read in the Go 1.27.3 source and not
measured. Decompression goes through `math/big`, which makes no such claim,
but it only handles public points.

No DHKEM should be used alone. `kem.All()` lists them so they are
tested and so the size tooling can read their sizes.

The hashed ElGamal adapter has no security proof in this repo or in its
source paper. See [security properties](../concepts/security-properties.md).

## Why P-521

A proposal for a Bitcoin base-layer cryptography upgrade, posted on
2026-12-07 to Delving Bitcoin, picks P-521 as its elliptic curve. If the
base layer moves to it, Lightning hybrids should be able to pair with the
same curve. The reasoning and the post are in
[ADR-007](../../adr/007-p521-dhkem.md).

## Why secp512k1

The owner asked for it on 2026-12-09 as the 512-bit member of the same
curve family as secp384k1. No further rationale is recorded. The decision is
in [ADR-008](../../adr/008-secp512k1-dhkem.md). The curve is
`y^2 = x^3 + 7` over a field of size `2^512 - 314,258,493`, and the
finneycurves repository calls it the first hit of the secp384k1 rule at a
512-bit field. That repository's nickname for it is Finney-512, and for
secp384k1 Finney-384; this repository uses the systematic names.

## Why secp384k1

The owner's stated reason is in [open questions](../open-questions.md) under
claims that need a source. In short: a larger curve is meant to leave margin
if elliptic-curve discrete logs get easier, keeping the hybrid worthwhile.
The figure the owner mentioned comes from a rumor, reported on 2026-12-05,
that a 256-bit curve may be worth about 85 bits and a 384-bit curve 128;
see [the 2026 claims](../sources/ecdlp-claims-2026.md).
