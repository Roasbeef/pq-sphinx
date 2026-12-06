---
title: Kaiburr
type: scheme
updated: 2026-12-05
sources: [kem/mlkem.go, docs/raw/2026-12-05-eprint-papers.md, docs/raw/2026-12-05-owner-direction.md, docs/raw/2026-12-05-kaiburr-reference-code.md, kem/kaiburr.go, kem/lattice.go, kem/lattice_test.go, cmd/onionsize/main.go]
---

# Kaiburr

Kaiburr is ML-KEM scaled to much larger module ranks, proposed by Adhikari,
Lyubashevsky and Schwabe in ePrint 2026/2730
([source page](../sources/kaiburr-paper.md)). The owner's stated reason for
designing around it: "the general idea is that kaiburr can actually give us
additiona breathing room" ([owner direction](../sources/owner-direction.md)).

**It is implemented in this repository**, as three more instances of a
rank-generic ML-KEM in `kem/lattice.go`; see [Implementation](#implementation)
below for what that code is and how it is checked. The parameter and cost
tables in this page are copied from the paper unless a sentence says
otherwise. The paper is a preprint and Kaiburr is not standardized.

## What changes from ML-KEM

The paper lists three changes and says everything else is untouched,
including the ring, the modulus q = 3,329, the NTT, the Fujisaki-Okamoto
transform and the symmetric primitives.

The module rank k goes from ML-KEM's 2, 3 or 4 up to 7, 18 or 24.

The centered binomial noise is replaced by a one-parameter family `f(t)` on
the same support, minus two to two. The probability of plus or minus two is
`2^-t`, of plus or minus one is 1/4, and of zero is `1/2 - 2^-(t-1)`. At
t = 4 this is exactly ML-KEM-768's noise. Raising t thins the tail, which
keeps the decryption-failure probability below `2^-128` as k grows. With
ML-KEM's own noise, the paper finds k = 7 is the largest rank that stays
under that bound.

Ciphertext compression is removed. Both ciphertext polynomials are sent at
full 12-bit precision. That makes ciphertexts larger than an ML-KEM-style
compressed one would be, and in exchange the failure bound becomes formally
provable.

## Parameter sets

| | Kaiburr-1792 | Kaiburr-4608 | Kaiburr-6144 |
|---|---:|---:|---:|
| Module rank k | 7 | 18 | 24 |
| Noise | f(4) | f(6) | f(8) |
| Public key (bytes) | 2,720 | 6,944 | 9,248 |
| Ciphertext (bytes) | 3,072 | 7,296 | 9,600 |
| Core-SVP, classical / quantum | 479 / 434 | 1,281 / 1,162 | 1,717 / 1,557 |
| Lattice estimator, cheapest attack (log2) | 467.3 | 1,268.9 | 1,694.3 |
| Decryption failure, machine-checked bound | 2^-133 | 2^-133 | 2^-139 |
| Decryption failure, Kyber-script estimate | 2^-133.7 | 2^-134.1 | 2^-139.9 |

The name gives the lattice dimension, 256 times k. Sizes follow from the
rank: a public key is `384k + 32` bytes and a ciphertext `384(k + 1)` bytes.
The sizes that the three schemes in `kem/kaiburr.go` report match the table;
`TestWireSizes` and `TestKaiburrParameters` check them, and `make sizes`
prints them.

For comparison the paper gives 117/106, 181/164 and 253/230 for the three
[ML-KEM](ml-kem.md) sets under the same scripts. The parameter sets were
chosen to stay inside the communication budget of FrodoKEM-640, whose public
key is 9,616 bytes and ciphertext 9,720.

## Cost

Median cycle counts for the C/asm AVX2 implementations on an Intel Core
i7-8700K (Coffee Lake), from the paper's Table 9:

| Scheme | KeyGen | Encaps | Decaps |
|---|---:|---:|---:|
| ML-KEM-1024 | 59,973 | 62,274 | 67,846 |
| Kaiburr-1792 | 156,156 | 159,719 | 173,015 |
| Kaiburr-4608 | 814,685 | 821,346 | 848,608 |
| Kaiburr-6144 | 1,367,405 | 1,376,530 | 1,411,130 |

The paper summarizes the first two rows as Kaiburr-1792 taking 2.5 to 2.6
times the cycles of ML-KEM-1024. Its reference (non-AVX2) C code is reported
as about 541% slower on average on this machine. A pure Go implementation
would not match the AVX2 figures.

For the onion, decapsulation is the cost every hop pays per packet, and
encapsulation is paid by the sender once per hop.

## Why it fits the interface

Kaiburr keeps ML-KEM's three algorithms with the same inputs and outputs.
The paper's ACC implementation is validated against a Python model that
subclasses an ML-KEM class, overrides the noise sampler and disables
compression, which is a fair summary of how small the delta is. The secret is
32 bytes. So it implements `kem.Scheme` with no change to the interface. See
[the KEM interface](../concepts/kem-interface.md).

## Implementation

`kem/lattice.go` is ML-KEM (FIPS 203) written with three things as
parameters: the module rank `k`, a noise sampler, and the ciphertext
compression widths `du` and `dv`, where a width of 12 means no compression.
Everything else (the ring, the modulus, the NTT, the transform with implicit
rejection, the hashes) is shared. Products in the NTT domain are reduced as
they are added, so the sum stays reduced at any rank; this avoids the
accumulator overflow that the paper describes for ranks above 4.
`kem/kaiburr.go` then defines three schemes on top of it.

| Scheme | Rank k | Noise | Compression `du`, `dv` |
|---|---:|---|---|
| `kem.Kaiburr1792` | 7 | f(4) | 12, 12 |
| `kem.Kaiburr4608` | 18 | f(6) | 12, 12 |
| `kem.Kaiburr6144` | 24 | f(8) | 12, 12 |

The f(t) sampler reads t bits per coefficient, least significant first, and
computes `(2*a_t - 1) * (1 - a_1 + 2 * a_1*...*a_(t-1))`. The bit order is
from section 6.2 and algorithm 1 of the paper, and the match with the
reference code described below confirms it. The PRF is SHAKE256 over the seed
and a nonce byte, and supplies `t * 256 / 8` bytes per polynomial, which is
128, 192 and 256 bytes for t = 4, 6 and 8.

Two behaviors are deliberate. `ParsePublicKey` rejects a public key with a
coefficient that is not below q, which is the modulus check of FIPS 203 and
which the reference C code does not make. A ciphertext with such a
coefficient is not rejected when parsed. It decapsulates to the
implicit-rejection secret, as in the reference code. Without compression a
ciphertext coefficient below `4096 - q` has two 12-bit encodings that decrypt
alike, and the re-encryption check is what tells them apart.

The three schemes are in `kem.All()`, so `TestEndToEnd` runs each of them
through packet construction and processing.

### How each claim is known

Tested, against standard ML-KEM. Since 2026-12-05 the exported ML-KEM sets
([ML-KEM](ml-kem.md)) are this generic code, at k = 2, 3 and 4 with ML-KEM's
noise and compression. `TestGenericMatchesMLKEM` checks that they produce the
same public keys, ciphertexts, shared secrets and rejection secrets as circl
(50 seeds at each rank) and, at k = 3 and 4, as Go's `crypto/mlkem` (10 seeds
at each rank). It covers all the shared code except the f(t) sampler and the
uncompressed encoding.

Tested, against the authors' reference code. The authors publish no
known-answer files, but their C implementation has a `test_vectors` program
(see [the source page](../sources/kaiburr-reference-code.md)). Built for
k = 7, 18 and 24, the SHA-256 of its first 600 output lines, which is 100
iterations of public key, secret key, ciphertext, both shared secrets and the
secret for a random rejected ciphertext, equals the SHA-256 of what the Go
code produces, for all three sets. The hashes are pinned in
`TestKaiburrMatchesReference`. The program runs 10,000 iterations and only
the first 100 were compared.

Tested, in pieces. `TestKaiburrNoise` feeds the sampler every t-bit pattern
once and checks the resulting distribution against the paper's, and pins
sample values to the formula. `TestKaiburrParameters` pins rank, noise and
sizes to the paper's table. The field reduction, compression, NTT and bit
packing each have their own test against a direct formula or a schoolbook
product; see [testing](../implementation/testing.md).

Proven, for the arithmetic only. The Lean library `PqKaiburr` models the
field operations, compression, the noise samplers and bit packing of
`kem/lattice.go` and proves each equal to its formula. It does not prove the
inverse NTT or ring multiplication, the model is transcribed by hand and not
extracted from the Go, and these are functional properties, not security. See
[its README](../../formal/lean/PqKaiburr/README.md).

Not modelled. The ProVerif model treats every KEM as ideal. Kaiburr is an
implicit-rejection KEM, the case `kem-implicit.pvl` covers, so the symbolic
result applies to the packet logic around it and says nothing about Kaiburr
itself.

Not done. There is no constant-time audit. The code avoids secret-dependent
branches and division in the obvious places, and nothing has checked it.
There are no benchmarks, so the cost table above is the paper's AVX2 figures
and not a measurement of this code, which will be slower. Nothing here
proves that Kaiburr is secure.

## What it does to the onion

From the [size tables](../concepts/packet-sizes.md), generated by
`go run ./cmd/onionsize`: Kaiburr-1792 costs 3,204 bytes per hop and fits
exactly 20 hops in one Lightning message, alone or as a hybrid with
secp384k1. Kaiburr-4608 fits 8 hops and Kaiburr-6144 fits 6.

## Caveats from the paper

The paper positions Kaiburr as a partner for FrodoKEM in hybrids, not as a
standalone replacement for ML-KEM. It is a preprint, received 2026-11-03. Its
Jasmin implementations are machine-checked for constant time but not for
functional correctness, which the paper lists as future work. That check
does not extend to the Go code in this repository. Kaiburr is not
standardized.
