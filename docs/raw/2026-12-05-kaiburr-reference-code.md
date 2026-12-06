# Kaiburr reference C implementation: an observation

This file records what was done with the authors' reference code on
2026-12-05. It is an observation by the agent, not a copy of any source. No
file from the repository below is stored here, and none of its source was
copied into the Go code.

## What was fetched

The repository `github.com/swechchhaad/kaiburr-c`, a fork of
`pq-crystals/kyber`, read at commit
`21c01b890c346301d7cfc4265274d361890626ce`. The repository has no license
file. For that reason nothing from it is vendored here, and the Go code in
`kem/lattice.go` and `kem/kaiburr.go` was written from FIPS 203 and the
paper.

The authors publish no known-answer files. The `ref/` directory has a
program, `test_vectors`, that prints a key pair, a ciphertext, both shared
secrets and the secret for a random ciphertext, drawing all its randomness
from a deterministic generator, which is SHAKE128 of the empty string. It
runs 10,000 iterations.

## How it was built and compared

The program was compiled on the development machine with `-DKYBER_K` set to
7, 18 and 24, one build for each of Kaiburr-1792, Kaiburr-4608 and
Kaiburr-6144. For each build, the first 600 lines of output were hashed with
SHA-256. Six lines make an iteration (public key, secret key, ciphertext,
both shared secrets, and the secret for a random rejected ciphertext), so 600
lines is 100 iterations. The Go code was driven from the same SHAKE128 stream
in the same order, its output was formatted the same way, and the same
number of lines was hashed.

## Result

The hashes are equal, for all three sets.

| Set | `-DKYBER_K` | SHA-256 of the first 600 lines |
|---|---:|---|
| Kaiburr-1792 | 7 | `5623e3b763a1b7cc2f4d2bb56db0f3e764c472606a99f762bdb77103e1b90f66` |
| Kaiburr-4608 | 18 | `ac9dcb90db5baba7358790cb47cf9b29baf692fd531ff80c0a9abad3db32966f` |
| Kaiburr-6144 | 24 | `9aa41c80834b3155b4acc8697a1782d8425af00f794dd092897478a20b95daa4` |

The three values are pinned in `TestKaiburrMatchesReference` in
`kem/lattice_test.go`. Only the first 100 of the 10,000 iterations were
compared.

## Other repositories by the authors

Seen by reading GitHub on 2026-12-05 and not otherwise examined:
`swechchhaad/kaiburr-jasmin`, `swechchhaad/acc`, `swechchhaad/kaiburr-bounds`
and `cryptojedi/kaiburr`. A mirror of the paper's PDF is at
<https://cryptojedi.org/papers/kaiburr-20261103.pdf>; pages 3 to 15 were
read from it on 2026-12-05.
