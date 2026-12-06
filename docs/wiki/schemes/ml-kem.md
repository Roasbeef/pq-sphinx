---
title: ML-KEM
type: scheme
updated: 2026-12-05
sources: [kem/mlkem.go, kem/lattice.go, kem/circl_test.go, kem/kem_test.go, kem/lattice_test.go, docs/adr/006-ml-kem-on-the-lattice-code.md, docs/raw/2026-12-05-eprint-papers.md, docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md]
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

`kem/mlkem.go` defines `MLKEM512`, `MLKEM768` and `MLKEM1024` as
`latticeScheme` values, the rank-generic code in `kem/lattice.go` that the
[Kaiburr](kaiburr.md) sets also run on. ML-KEM-512 uses module rank 2 with
the eta = 3 sampler `cbd3` for the key secret, the error and the encryption
randomness, and eta = 2 (`cbd2`) for the two error terms of an encryption,
with ciphertext compression widths du = 10 and dv = 4. ML-KEM-768 is rank 3
with `cbd2` for both and du = 10, dv = 4. ML-KEM-1024 is rank 4 with `cbd2`
for both and du = 11, dv = 5. These are read from the scheme definitions in
`kem/mlkem.go`. ML-KEM-512 is the only set whose two noise distributions
differ, which is why `latticeScheme` has two noise fields, `noise` and
`encNoise`.

Until 2026-12-05 the three sets ran on circl, through an adapter. The owner
moved them to the lattice code that day, recorded in
[ADR-006](../../adr/006-ml-kem-on-the-lattice-code.md). The reason is
measured. On the benchmark machine, a hop under circl's ML-KEM-768 cost
1,362.1 microseconds and under the lattice code it costs 129.7, because
circl's assembly made the SHA-256 after each decapsulation far slower. The
numbers and the setup are in [benchmarks](../implementation/benchmarks.md).
The cause of that slowdown is inferred, not confirmed, and has not been
reported to circl. The cost of the move is that every lattice scheme here
now runs on code this project wrote, and that code has had no
constant-time audit.

The key seed is 64 bytes, the `d` and `z` seeds of FIPS 203 concatenated,
and the encapsulation seed is 32 bytes, as `KeySeedSize` and
`EncapSeedSize` in `kem/lattice.go` return them. The private key held in
memory is the lattice code's own form, not circl's. Nothing in this repo
serializes a private key; a caller stores the 64-byte seed and calls
`DeriveKeyPair`. The bytes on the wire are unchanged by the move:
`testdata/vectors.json` was not regenerated and `TestVectors` passes.

## How it is checked

`circlScheme`, the adapter, now lives in `kem/circl_test.go` and wraps circl
only for tests, as `circlMLKEM512`, `circlMLKEM768` and `circlMLKEM1024`.
circl stays in `go.mod` for that reason.

`TestGenericMatchesMLKEM` runs 50 seeds through each of the three exported
sets and the matching circl scheme. The same 64-byte key seed and 32-byte
encapsulation seed must give the same public key, ciphertext and shared
secret, and a mauled and a random ciphertext must give the same rejection
secret. For the 768 and 1024 sets the test also runs 10 seeds against the
standard library's `crypto/mlkem`. This is the first check ML-KEM-512 has had
against an independent implementation in this repository: before the move it
ran on circl alone, and the standard library does not implement it.

`TestMLKEMMatchesStdlib` still runs twenty random seeds for the 768 and 1024
sets: the same seed must give the same public key, and each side must
decapsulate the other's ciphertexts to the same secret. It now exercises the
lattice code. All of these pass as of 2026-12-05.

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
