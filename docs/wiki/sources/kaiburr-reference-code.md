---
title: "Source: the Kaiburr reference C implementation"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-kaiburr-reference-code.md, kem/lattice_test.go]
---

# Source: the Kaiburr reference C implementation

The authors of the [Kaiburr paper](kaiburr-paper.md) publish a reference C
implementation at `github.com/swechchhaad/kaiburr-c`, a fork of
`pq-crystals/kyber`. It was read at commit
`21c01b890c346301d7cfc4265274d361890626ce`. The repository has no license
file, so none of its source is copied into this repository. What is recorded
is an observation of its output, in
[the raw note](../../raw/2026-12-05-kaiburr-reference-code.md).

## What it provides

The authors publish no known-answer test files. The `ref/` directory has a
program, `test_vectors`, that prints keys, ciphertexts and shared secrets
from a deterministic generator, SHAKE128 of the empty string. That output is
the only reference data available, and it is what
[the Kaiburr implementation](../schemes/kaiburr.md) is checked against.

## What was done with it

On 2026-12-05 the program was compiled with `-DKYBER_K` set to 7, 18 and 24
on the development machine. The SHA-256 of the first 600 lines of its output
(100 iterations: public key, secret key, ciphertext, both shared secrets, and
the secret for a random rejected ciphertext) equals the SHA-256 of what the
Go code produces, for all three sets. The three hashes are in the raw note
and pinned in `TestKaiburrMatchesReference`. The program runs 10,000
iterations and only the first 100 were compared.

This is a test that two implementations agree on those inputs. It does not
show that either is correct beyond that, and it says nothing about security.

## Other repositories

The same authors have `swechchhaad/kaiburr-jasmin`, `swechchhaad/acc`,
`swechchhaad/kaiburr-bounds` and `cryptojedi/kaiburr`. They were seen on
GitHub and not examined. A mirror of the paper's PDF is at
<https://cryptojedi.org/papers/kaiburr-20261103.pdf>.

## Caveats

The code has no license file, so reusing it is not permitted by anything
read. The comparison covers 100 of 10,000 iterations. The reference is a
research artifact of a preprint.
