---
title: Benchmarks
type: implementation
updated: 2026-12-07
sources: [docs/raw/2026-12-05-benchmarks.md, docs/raw/2026-12-05-benchmarks-after-switch.md, docs/raw/2026-12-05-simd-experiment.md, bench_test.go, kem/bench_test.go, Makefile]
---

# Benchmarks

What the KEM operations and the packet operations cost, measured on one
machine. Every figure on this page is the median of five passes, in
microseconds, computed from output kept verbatim in `docs/raw/`. The main
tables are from [the second run](../../raw/2026-12-05-benchmarks-after-switch.md),
made after the ML-KEM sets moved off circl. The largest spread between the
fastest and slowest of five passes in that run was 12.9% of the median;
most were under 3%.

Both runs predate the P-521 schemes added on 2026-12-07
([ADR-007](../../adr/007-p521-dhkem.md)). `BenchmarkKEM` and the packet
benchmarks iterate over `kem.All()`, so `make bench` now covers them, but no
P-521 run has been recorded and this page has no figure for them.

## How it was run

`make bench` runs `go test -run xxx -bench . -count 5 ./...`. Both recorded
runs were made on 2026-12-05 on a 13th Gen Intel Core i9-13900K under
Linux, linux/amd64, Go 1.27.3, pinned to logical CPUs 0 to 15. The machine
was not idle: its load average was between 2 and 4 on 32 logical CPUs
during the first run.

`BenchmarkKEM` times `DeriveKeyPair`, `Encapsulate` and `Decapsulate` for
each scheme. `BenchmarkNewPacket` times building the packet for a five-hop
route with 99-byte payloads. `BenchmarkProcess` times what the first hop
does with that packet: parsing the wire bytes, one decapsulation, the HMAC
check and the peel. The replay log is left out. Packets are sized for
twenty hops, or for 8 and 6 under Kaiburr-4608 and Kaiburr-6144.

The classical baseline is lightning-onion v1.4.0, which is not a dependency
of this repository. It was measured once, by a separate one-file module on
the same machine during the first run, with the same route shape, peeling
with `ReconstructOnionPacket`, which also skips the replay log. The file is
in [the first raw record](../../raw/2026-12-05-benchmarks.md). It was not
measured again for the second run.

## KEM operations

Microseconds.

| Scheme | DeriveKeyPair | Encapsulate | Decapsulate |
|---|---:|---:|---:|
| ML-KEM-512 | 26.9 | 31.0 | 44.0 |
| ML-KEM-768 | 41.9 | 47.3 | 64.8 |
| ML-KEM-1024 | 62.7 | 68.3 | 90.9 |
| Kaiburr-1792 | 161.9 | 166.2 | 203.6 |
| Kaiburr-4608 | 895.6 | 900.9 | 990.2 |
| Kaiburr-6144 | 1,553.6 | 1,559.5 | 1,676.1 |
| DHKEM-secp256k1 | 29.9 | 154.1 | 116.1 |
| DHKEM-secp384k1 | 30.3 | 102.5 | 72.1 |
| DHKEM-secp256k1+ML-KEM-768 | 73.5 | 198.3 | 188.5 |
| DHKEM-secp384k1+ML-KEM-768 | 72.8 | 155.2 | 141.1 |
| DHKEM-secp384k1+ML-KEM-1024 | 96.9 | 176.7 | 171.2 |

Decapsulation is what a hop pays for each packet, encapsulation is what a
sender pays for each hop, and key derivation is what a hop on a blinded
path would pay under [ADR-005](../../adr/005-route-blinding-by-delegated-key.md),
on top of a second decapsulation.

All six lattice rows are the same generic code in `kem/lattice.go`, which
has not been tuned. The Kaiburr paper's AVX2 figures do not apply to it;
see [the Kaiburr page](../schemes/kaiburr.md).

## Packet operations

Microseconds. The last column is `Process` divided by lightning-onion's
236.7.

| Scheme | NewPacket, 5 hops | Process, one hop | Process against lightning-onion |
|---|---:|---:|---:|
| lightning-onion v1.4.0 (classical Sphinx) | 771.2 | 236.7 | 1.0x |
| ML-KEM-512 | 518.3 | 86.6 | 0.37x |
| ML-KEM-768 | 730.9 | 129.7 | 0.55x |
| ML-KEM-1024 | 1,023.4 | 180.8 | 0.76x |
| Kaiburr-1792 | 2,187.8 | 347.9 | 1.47x |
| Kaiburr-4608 | 5,767.5 | 1,133.4 | 4.79x |
| Kaiburr-6144 | 9,038.2 | 1,815.9 | 7.67x |
| DHKEM-secp256k1 | 826.2 | 127.0 | 0.54x |
| DHKEM-secp384k1 | 608.3 | 85.3 | 0.36x |
| DHKEM-secp256k1+ML-KEM-768 | 1,502.5 | 246.9 | 1.04x |
| DHKEM-secp384k1+ML-KEM-768 | 1,277.4 | 199.6 | 0.84x |
| DHKEM-secp384k1+ML-KEM-1024 | 1,600.1 | 251.6 | 1.06x |

A hop under ML-KEM-768 costs about half of what a classical Sphinx hop
costs on this machine, and a hop under the secp256k1 hybrid costs about the
same. A Diffie-Hellman KEM Sphinx hop is about half the classical cost,
because it does one scalar multiplication where classical Sphinx does two.
Kaiburr-1792 is about one and a half times the classical cost. The two
larger Kaiburr sets cost one to two milliseconds per hop, nearly all of it
the decapsulation.

Building a five-hop packet is a little faster than lightning-onion under
ML-KEM-512 and ML-KEM-768, and slower under every other scheme that
contains a lattice KEM, since the sender does one encapsulation per hop.

## Why ML-KEM moved off circl

The first run had ML-KEM backed by circl, and two of its rows did not add
up: a hop under ML-KEM-768 cost 1,362.1 microseconds while its
decapsulation cost 17.5, and it cost more than a hop under Kaiburr-1792
with a packet three times the size.

What was measured, with a throwaway benchmark recorded in the first raw
record: an HMAC-SHA256 and a ChaCha20 pass over 24,000 bytes take 43.8
microseconds together. After a circl ML-KEM-768 decapsulation the same work
takes 1,292. The HMAC alone accounts for it, at 1,262. The ChaCha20 pass
alone is unaffected, at 48.6 with the decapsulation included. The same
work after a decapsulation by the lattice code takes 109 in total.

What is inferred and not verified: the cause. The pattern fits the known
cost of mixing AVX and SSE code. circl's ML-KEM uses AVX2 assembly on
amd64, and if it returns without clearing the upper halves of the vector
registers, later code that uses older SSE encodings runs slowly until
something clears them. Go's SHA-256 on this CPU would be such code, and its
ChaCha20 would not. No one has read circl's assembly to confirm this, and
no upstream report has been searched for or filed. On the arm64 development
machine a single unrepeated pass showed no such effect.

A later experiment supports that reading without settling it for circl. Vector
code written with Go's own `simd/archsimd` package produced the same
slowdown in this repository's code, and one VZEROUPPER at the end of each
vector routine removed it; see the section on the SIMD experiment below. That shows the
mechanism exists on this machine. It is still not a reading of circl's
assembly.

The owner moved the three ML-KEM sets to the lattice code on 2026-12-05
([ADR-006](../../adr/006-ml-kem-on-the-lattice-code.md)). Before and after,
on the same machine:

| Scheme | Decapsulate, circl | Decapsulate, now | Process, circl | Process, now | NewPacket, circl | NewPacket, now |
|---|---:|---:|---:|---:|---:|---:|
| ML-KEM-512 | 12.8 | 44.0 | 1,024.3 | 86.6 | 410.2 | 518.3 |
| ML-KEM-768 | 17.5 | 64.8 | 1,362.1 | 129.7 | 546.4 | 730.9 |
| ML-KEM-1024 | 23.3 | 90.9 | 1,871.1 | 180.8 | 753.6 | 1,023.4 |
| DHKEM-secp256k1+ML-KEM-768 | 299.8 | 188.5 | 1,685.6 | 246.9 | 1,317.8 | 1,502.5 |
| DHKEM-secp384k1+ML-KEM-768 | 250.7 | 141.1 | 1,646.5 | 199.6 | 1,096.7 | 1,277.4 |
| DHKEM-secp384k1+ML-KEM-1024 | 313.1 | 171.2 | 2,213.9 | 251.6 | 1,294.2 | 1,600.1 |

The lattice code's own arithmetic is three to four times slower than
circl's, and a hop is still about ten times faster with it, because the
hop's cost was dominated by the slowed hashing. Building a packet got
slower by about a third, since five slower encapsulations are not followed
by enough hashing for the slowdown to have mattered there.

The first run also showed a hybrid's decapsulation costing more than the
sum of its halves: 299.8 for DHKEM-secp256k1+ML-KEM-768 against 116.1 and
17.5. In the second run it is 188.5 against 116.1 and 64.8, which
is the sum plus the combiner. So the excess was the same effect.

## An experiment with Go's SIMD package

The owner asked whether Go's new SIMD support would speed up the lattice
code. It does, and the experiment is not merged. Everything in this section
comes from [the raw record](../../raw/2026-12-05-simd-experiment.md), which
also holds the code.

Go 1.27.3 has `simd/archsimd`, which exists only with `GOEXPERIMENT=simd`
and only on amd64. In a scratch copy of the tree, the transform, its inverse
and the multiply-accumulate were rewritten on 16 lanes of 16 bits with
Montgomery multiplication, behind a build tag, with the scalar code kept as
the default. With the experiment on, the whole test suite passes on the
benchmark host, and a new test compares the three vector routines with the
scalar ones on 20,000 polynomials.

Medians of five in microseconds, scalar and vector passes run back to back.
The host was more loaded than for the tables above, so these two columns
compare only with each other.

| Benchmark | Scalar | Vector | Ratio |
|---|---:|---:|---:|
| ML-KEM-768 DeriveKeyPair | 42.5 | 29.9 | 0.70 |
| ML-KEM-768 Encapsulate | 47.5 | 30.4 | 0.64 |
| ML-KEM-768 Decapsulate | 65.0 | 40.0 | 0.62 |
| Kaiburr-1792 Decapsulate | 203.7 | 130.7 | 0.64 |
| Kaiburr-6144 Decapsulate | 1,677.7 | 1,183.5 | 0.71 |
| Process, ML-KEM-512 | 126.8 | 113.9 | 0.90 |
| Process, ML-KEM-768 | 173.1 | 142.7 | 0.82 |
| Process, ML-KEM-1024 | 238.5 | 203.9 | 0.85 |
| Process, Kaiburr-1792 | 464.4 | 391.1 | 0.84 |
| Process, Kaiburr-4608 | 1,155.0 | 887.1 | 0.77 |
| Process, Kaiburr-6144 | 1,820.7 | 1,342.9 | 0.74 |
| Process, DHKEM-secp256k1+ML-KEM-768 | 288.7 | 267.1 | 0.93 |

So a lattice KEM operation takes between 0.61 and 0.74 of the time, and a
hop 7 to 26 percent less, with the hybrids at the low end. An ML-KEM-768 decapsulation at 40.0 is
below the standard library's 45.2 from the first run. `NewPacket` moved by
less than the noise for the ML-KEM sets (991.6 to 1,069.8 for ML-KEM-768)
and dropped for the two larger Kaiburr sets. The transform's two shortest
layers, the samplers, the packing and Keccak are still scalar, so this is
not the ceiling.

Two things went wrong on the way, and both bear on whether to merge it.

The first version reproduced the circl slowdown. With the vector code in
and nothing clearing the upper halves of the vector registers, a hop under
ML-KEM-768 took 1,390.0 microseconds, and benchmarks of schemes with no
lattice KEM slowed down too, because they ran later in the same process. A
call to `archsimd.ClearAVXUpperBits` at the end of each vector routine
fixed it. The package's documentation says the compiler may do this itself
in a later release. Until then, forgetting one call costs a factor of
eight, and no test in this repository would notice.

The experiment flag has an effect of its own. A hop under DHKEM-secp256k1,
which runs no lattice code, takes 128.7 microseconds without the flag and
about 280 with it, and that holds on a tree that does not contain the
vector code. The cause was not looked for.

Not merged, for these reasons: the package is experimental and its API may
change, it covers one architecture, the flag slows unrelated code on this
machine, the vector path is a second implementation that the Lean model
does not describe, and it has had no constant-time review. The measured
gain is real, and the code is kept in the raw record so that it can be
picked up when the package is no longer behind an experiment.

## What this does not say

One machine, a loaded host, and no arm64 figures beyond a smoke run.
Nothing about memory beyond the allocation counts in the raw records. The
replay log is excluded on both sides. lightning-onion was measured through
its public API with one choice of packet filler, and only in the first
run. No code here has been tuned, and none has had a constant-time audit,
so these are costs of the code as written and not of the schemes.
