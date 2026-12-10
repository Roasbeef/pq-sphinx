# ADR-008: secp512k1 as a fourth classical half for hybrids

Date: 2026-12-09. Status: accepted. Adds to ADR-004; changes nothing it
decided.

## Context

The hybrids pair a lattice KEM with a hashed-ElGamal DHKEM (ADR-004). The
DHKEM ran over secp256k1, secp384k1 or, since ADR-007, NIST P-521. On
2026-12-09 the owner asked for the 512-bit curve of the finneycurves
repository (<https://github.com/roasbeef/finneycurves>) as a classical
half. That repository describes it as the first hit of the secp384k1 rule
at a 512-bit field, and as a candidate. It nicknames the curve Finney-512
and secp384k1 Finney-384; this repository keeps the systematic names, which
are what the code reports.

## Decision

`kem.DHKEMSecp512k1` is the DHKEM over secp512k1, named `DHKEM-secp512k1`.
Two hybrids are exported and listed in `kem.All()`:
`kem.Secp512k1MLKEM768` (`DHKEM-secp512k1+ML-KEM-768`) and
`kem.Secp512k1MLKEM1024` (`DHKEM-secp512k1+ML-KEM-1024`). The construction,
KDF and combiner are the ones the spec already defines; only the group is
new, and the KDF name string is `secp512k1`.

The curve is `y^2 = x^3 + 7` over a field of size `2^512 - 314,258,493`.
Points travel as 64-byte x-only encodings, the encoding secp384k1 uses, and
the Diffie-Hellman output is the 64-byte x-coordinate. A seed is 64 bytes
read directly as a big-endian scalar; zero or a value not below the group
order is rejected. The order is 512 bits and `2^512` minus it is 257 bits,
so a uniform seed is out of range with probability about 2^-255, inside the
2^-127 bound the spec states. The group comes from the `secp512k1`
subpackage of `github.com/roasbeef/finneycurves`, at pseudo-version
`v0.0.0-20261206222006-41a059df9452` (commit `41a059d`). The secp384k1
dependency is unchanged.

The finneycurves repository states that the curve parameters are proven in
Lean and checked by a script. That is its statement. It was not checked
here, and it is not a security proof of this scheme.

The scheme is experimental in the same way as secp384k1: no outside
review, and no constant-time claim for variable-base scalar multiplication.
A suite that names it is experimental.

## Consequences

A secp512k1 hybrid hop costs 64 bytes more than an ML-KEM hop. From
`make sizes`:

| Scheme | Public key | Ciphertext | Per hop | Max hops |
|---|---:|---:|---:|---:|
| DHKEM-secp512k1+ML-KEM-768 | 1,248 | 1,152 | 1,284 | 50 |
| DHKEM-secp512k1+ML-KEM-1024 | 1,632 | 1,632 | 1,764 | 37 |

`kem.All()` lists seventeen schemes. No bytes of any existing scheme change.

The module gains one dependency. `TestWireSizes` pins the three new sizes
and `TestDHKEMRejectsInvalidPoints` runs over the new DHKEM.

Not done: there is no known-answer test of the group against an outside
source, so the group is checked only by the generic round-trip and
rejection tests. `testdata/vectors.json` was not regenerated and has no
route for these schemes. No benchmark was run. The Goose translation
snapshot under `docs/formal/goose/` was not regenerated and `make goose`
was not run.

The root package is unchanged. It still names no scheme.

## Considered and not done

**Reducing the seed modulo the order, or masking bits.** The seed is
already within 2^-255 of always being in range, so neither is needed.

**A compressed encoding with a parity byte.** It costs one byte per hop and
the x-only encoding is already what secp384k1 uses, with the same
argument that the Diffie-Hellman x-coordinate does not depend on the sign.
