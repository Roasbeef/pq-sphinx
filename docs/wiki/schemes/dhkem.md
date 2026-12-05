---
title: Diffie-Hellman KEMs
type: scheme
updated: 2026-12-05
sources: [kem/dhkem.go, kem/kem_test.go, go.mod]
---

# Diffie-Hellman KEMs

Two schemes wrap an elliptic-curve Diffie-Hellman exchange as a KEM:
`DHKEMSecp256k1` and `DHKEMSecp384k1`. Neither is post-quantum. They exist to
be the classical half of a [hybrid](hybrids.md), so that a hybrid stays
secure against a classical attacker if its lattice half breaks.

The construction, hashed ElGamal, is described on the
[hybrid KEMs](../concepts/hybrid-kems.md) page. This page covers the two
groups.

## The two groups

| | DHKEM-secp256k1 | DHKEM-secp384k1 |
|---|---|---|
| Curve | secp256k1 | [secp384k1](../sources/secp384k1-repo.md) |
| Library | `decred/dcrd/dcrec/secp256k1/v4` v4.4.1 | `roasbeef/secp384k1` at commit `9c16770` |
| Point encoding | 33 bytes, compressed | 48 bytes, x-only |
| Public key and ciphertext | 33 bytes | 48 bytes |
| Key seed and encapsulation seed | 32 bytes | 48 bytes |

Public key and ciphertext sizes are pinned by `TestWireSizes`. Seed sizes are
read from the code. Library versions are from `go.mod`.

Both groups sit behind `dhGroup`, a five-method interface private to the
package: a name, two sizes, `basePoint` to get a public point from a scalar,
and `dh` to multiply a point by a scalar and return the x-coordinate.

## Scalars

A seed is used directly as a big-endian private scalar. Zero and any value
not below the group order are rejected with `ErrSeed`, the error for a seed
of the wrong length or one that encodes a value the scheme cannot use. For a
uniform seed
the code comment puts that probability below `2^-127` on both curves, so
`GenerateKey` treats it as an error and does not retry.
`TestDHKEMRejectsInvalidPoints` checks the all-zero and all-ones seeds.

## Point validation

A public key or ciphertext that does not decode to a curve point is refused.
`ParsePublicKey` validates by running `dh` with the scalar one, which is the
cheapest way through the `dhGroup` interface. It checks the length first,
so only the scheme's own encoding is accepted: `TestDHKEMRejectsInvalidPoints`
appends 32 bytes to a valid key and requires `ErrPublicKey`, which for
secp256k1 is a 65-byte input, the length of an uncompressed point.
`Decapsulate` returns `ErrCiphertext` for a bad point. The test uses the all-zero encoding, which
is invalid on both curves: zero is not a compressed-point prefix, and x = 0
would need a square root of 7, which neither field has according to the test
comment.

## The x-only encoding on secp384k1

A 48-byte x-coordinate names a point up to sign. `secp384k1Group.dh` lifts it
to the point with even y and multiplies. The x-coordinate of a scalar
multiple is the same for a point and its negation, so the Diffie-Hellman
value does not depend on which one was meant. The code comment also notes
that the group has prime order and cofactor one, so a nonzero scalar times a
valid point is never the point at infinity.

On secp256k1 the 33-byte encoding carries the sign. Flipping the sign byte of
a ciphertext leaves the Diffie-Hellman x-coordinate unchanged but changes the
ciphertext, and the KDF hashes the ciphertext, so the secret differs.
`TestCiphertextBinding` covers that byte.

## Warnings

Neither scheme is constant time.

secp384k1 is experimental. The source comment on `DHKEMSecp384k1` says the
curve implementation "has had no outside review, and its variable-base scalar
multiplication is not constant time". The secp384k1 package documents
`ScalarMult` as variable time. Decapsulation multiplies an attacker-supplied
point by the long-term private scalar with that routine, which is the textbook
setting for a timing attack. The secp384k1 README says not to use the curve
for real keys.

The secp256k1 scheme is not constant time either. Its `dh` calls
`secp256k1.GenerateSharedSecret`, the library's ECDH routine, with the
long-term private scalar, and that routine makes no constant-time claim.
This is the specification's statement under side channels. The library's
documentation was not reread for this page, and nothing here has been
measured.

Neither scheme should be used alone. `kem.All()` lists them so they are
tested and so the size tooling can read their sizes.

The hashed ElGamal adapter has no security proof in this repo or in its
source paper. See [security properties](../concepts/security-properties.md).

## Why secp384k1

The owner's stated reason is in [open questions](../open-questions.md) under
claims that need a source. In short: a larger curve is meant to leave margin
if elliptic-curve discrete logs get easier, keeping the hybrid worthwhile.
The figure the owner mentioned comes from a rumor, reported on 2026-12-05,
that a 256-bit curve may be worth about 85 bits and a 384-bit curve 128;
see [the 2026 claims](../sources/ecdlp-claims-2026.md).
