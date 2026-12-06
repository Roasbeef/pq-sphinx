---
title: "Source: Kaiburr, ML-KEM at (much) higher security"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-eprint-papers.md, docs/raw/2026-12-05-kaiburr-reference-code.md]
---

# Source: Kaiburr, ML-KEM at (much) higher security

Swechchha Adhikari, Vadim Lyubashevsky and Peter Schwabe, Cryptology ePrint
Archive paper 2026/2730, received 2026-11-03 and approved 2026-11-05, 24
pages, CC0, a preprint. The PDF is not yet in `docs/raw/`; see the stand-in
file there. This summary was written from the copy the owner attached on
2026-12-05. Pages 1 to 20 were read, which is the whole body and the start of
the references.

## What it says

The paper asks how far ML-KEM can be scaled toward higher security while
keeping its ring, modulus and NTT, so that existing optimized code and
hardware carry over.

Raising the module rank k alone runs out quickly. With ML-KEM's noise and
modulus and no ciphertext compression, the decryption-failure probability
stays under `2^-128` only up to k = 7.

To go further, the paper replaces the centered binomial noise with a
one-parameter family `f(t)` that thins the tail of the distribution as t
grows, and it removes ciphertext compression. It then picks three parameter
sets, at k = 7, 18 and 24, sized to stay within the public key and ciphertext
budget of FrodoKEM-640. The largest reaches a Core-SVP estimate of 1,717 bits
classical.

Removing compression has a second effect: the decryption-failure bound can be
proven. The authors adapt an existing EasyCrypt framework and obtain
machine-checked bounds that closely track the heuristic estimates. For
ML-KEM-768 the paper says the provable bound is `2^-80` against a heuristic
`2^-164`, a gap that compression causes.

There are three implementations: C with AVX2 assembly, Jasmin with
machine-checked constant time, and assembly for a hardware coprocessor. The
benchmarks compare against FrodoKEM and HQC on three Intel processors.

The paper's main argument is about hybrids of two post-quantum schemes. It
recommends pairing Kaiburr with a smaller FrodoKEM set over using FrodoKEM's
larger sets alone.

The parameters, sizes and cycle counts are tabulated on the
[Kaiburr page](../schemes/kaiburr.md).

## What matters for this repo

Kaiburr keeps ML-KEM's key generation, encapsulation and decapsulation
interface, including the Fujisaki-Okamoto transform with implicit rejection
and a 32-byte secret. That is why it can sit behind
[`kem.Scheme`](../concepts/kem-interface.md) without changing the interface.

Its ciphertexts are 3,072, 7,296 and 9,600 bytes. In the onion that is the
per-hop cost, and the [size tables](../concepts/packet-sizes.md) show the
consequence: the smallest set still allows 20 hops in one Lightning message,
and the others do not.

The paper does not mention Sphinx, onion routing, mix networks or Lightning.
Using Kaiburr here is this project's idea, from the
[owner's direction](owner-direction.md).

## Caveats

The paper is a preprint from November 2026 and the scheme is not
standardized. The authors note that some deployments are constrained to
standardized schemes.

The Jasmin code is checked for constant time, not for functional
correctness. The paper lists extending the ML-KEM correctness proof to
Kaiburr as future work.

The paper says its software and scripts are publicly available on GitHub. The
link was not visible in the copy first read. The repositories were found
later by reading GitHub on 2026-12-05: `swechchhaad/kaiburr-c` (the reference
C code, read at commit `21c01b8`), `swechchhaad/kaiburr-jasmin`,
`swechchhaad/acc`, `swechchhaad/kaiburr-bounds` and `cryptojedi/kaiburr`.
Only the first was used; see
[the reference code source page](kaiburr-reference-code.md). A mirror of the
PDF is at <https://cryptojedi.org/papers/kaiburr-20261103.pdf>, and pages 3 to
15 were read from it on 2026-12-05, to check the sampler's bit order against
section 6.2 and algorithm 1.

The paper discloses that some EasyCrypt proof adaptation and some tests were
produced with the help of an AI model.

## Not read

Pages 21 to 24, the remainder of the reference list.
