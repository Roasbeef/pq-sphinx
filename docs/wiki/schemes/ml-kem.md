---
title: ML-KEM
type: scheme
updated: 2026-12-05
sources: [kem/mlkem.go, kem/kem_test.go, docs/raw/2026-12-05-eprint-papers.md, docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md]
---

# ML-KEM

ML-KEM is the lattice KEM NIST standardized in FIPS 203, formerly Kyber. It is
the baseline scheme for this format and the one the Delving post sizes
everything against.

## Parameter sets

| Scheme | Module rank k | Public key | Ciphertext | Core-SVP classical / quantum |
|---|---:|---:|---:|---:|
| ML-KEM-512 | 2 | 800 | 768 | 117 / 106 |
| ML-KEM-768 | 3 | 1,184 | 1,088 | 181 / 164 |
| ML-KEM-1024 | 4 | 1,568 | 1,568 | 253 / 230 |

The sizes are what the code reports, pinned by `TestWireSizes`. The module
ranks and the Core-SVP estimates are from section 2 of the Kaiburr paper,
which computed them with the Kyber team's scripts. They are that paper's
figures, not something measured here.

The Delving post recommends ML-KEM-768 for the transport key, according to a
fetch of the full post made on 2026-12-05. No suite has been made mandatory
for the onion; see [open questions](../open-questions.md).

## How it is built here

`kem/mlkem.go` defines `MLKEM512`, `MLKEM768` and `MLKEM1024`. Each is a
`circlScheme`, a thin adapter from `kem.Scheme` to the KEM interface of
Cloudflare's circl library, version 1.6.3 per `go.mod`.

The comment in the file gives the reason for circl over the Go standard
library's `crypto/mlkem`: circl covers ML-KEM-512, and it exposes
derandomized encapsulation, which the [test vectors](../implementation/test-vectors.md)
need. The standard library has neither in its public API.

The key seed is 64 bytes and the encapsulation seed 32, as circl reports
them. The private key is held as circl's expanded form in memory. Nothing in
this repo serializes a private key; a caller stores the 64-byte seed and
calls `DeriveKeyPair`.

## Checked against the standard library

`TestMLKEMMatchesStdlib` runs twenty random seeds through both
implementations for the 768 and 1024 sets. The same 64-byte seed must give
the same public key. A ciphertext from circl must decapsulate in the standard
library to the same secret, and one from the standard library must
decapsulate in circl. All pass as of 2026-12-05. ML-KEM-512 has no such check
because the standard library does not implement it.

`TestMLKEMRejectsUnreducedKey` confirms the FIPS 203 modulus check: a public
key encoding of all `0xff` bytes, whose 12-bit coefficients decode to 4,095
and so exceed q = 3,329, is refused for all three sets.

## Rejection behavior

ML-KEM rejects implicitly. A ciphertext of the right length that was not
produced for the key decapsulates without error to a secret unrelated to any
honest one. In the onion that surfaces as an HMAC mismatch.
`TestCiphertextBinding` flips bits across ML-KEM ciphertexts and confirms
none yields the original secret. A ciphertext of the wrong length is an
explicit `ErrCiphertext`.

## Why not stop here

ML-KEM-1024 is the highest standardized margin. The owner's interest in
[Kaiburr](kaiburr.md) is the extra margin it offers beyond that
([owner direction](../sources/owner-direction.md)), and the interest in [hybrids](hybrids.md) is to keep a
classical assumption in play in case lattices fail. Both are covered on their
own pages.
