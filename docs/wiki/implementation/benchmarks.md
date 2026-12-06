---
title: Benchmarks
type: implementation
updated: 2026-12-05
sources: [docs/raw/2026-12-05-benchmarks.md, bench_test.go, kem/bench_test.go, Makefile]
---

# Benchmarks

What the KEM operations and the packet operations cost, measured once on
one machine. Every figure on this page is the median of five passes, in
microseconds, computed from the output kept verbatim in
[the raw record](../../raw/2026-12-05-benchmarks.md). The largest spread
between the fastest and slowest of five passes was 18.4% of the median, on
a key generation benchmark; most were under 3%.

## How it was run

`make bench` runs `go test -run xxx -bench . -count 5 ./...`. The recorded
run was made on 2026-12-05 on a 13th Gen Intel Core i9-13900K under Linux,
linux/amd64, Go 1.27.3, pinned to logical CPUs 0 to 15. The machine was not
idle: its load average was between 2 and 4 on 32 logical CPUs. The code was
the tree at commit `3fb1257` plus the benchmark files.

`BenchmarkKEM` times `DeriveKeyPair`, `Encapsulate` and `Decapsulate` for
each scheme. `BenchmarkNewPacket` times building the packet for a five-hop
route with 99-byte payloads. `BenchmarkProcess` times what the first hop
does with that packet: parsing the wire bytes, one decapsulation, the HMAC
check and the peel. The replay log is left out. Packets are sized for
twenty hops, or for 8 and 6 under Kaiburr-4608 and Kaiburr-6144.

The classical baseline is lightning-onion v1.4.0, which is not a dependency
of this repository. It was measured by a separate one-file module on the
same machine in the same session, with the same route shape, peeling with
`ReconstructOnionPacket`, which also skips the replay log. The file is in
the raw record.

## A finding to read first

On this machine, HMAC-SHA256 is about forty times slower when it runs after
circl's ML-KEM code. That makes every circl-backed row of the packet table
below misleading, and it is the largest effect on this page.

What was measured, with a throwaway benchmark that is in the raw record: an
HMAC-SHA256 and a ChaCha20 pass over 24,000 bytes take 43.8 microseconds
together. After a circl ML-KEM-768 decapsulation, which itself takes 17.5,
the same work takes 1,292. The HMAC alone accounts for it, at 1,262. The
ChaCha20 pass alone is unaffected, at 48.6 with the decapsulation included.
The same symmetric work after a decapsulation by the pure Go lattice code
in `kem/lattice.go`, at the same parameters, takes 109 in total.

What is inferred and not verified: the cause. The pattern fits the known
cost of mixing AVX and SSE code. circl's ML-KEM uses AVX2 assembly on
amd64, and if it returns without clearing the upper halves of the vector
registers, later code that uses older SSE encodings runs slowly until
something clears them. Go's SHA-256 on this CPU would be such code, and its
ChaCha20 would not. No one has read circl's assembly to confirm this, and
no upstream report has been searched for or filed. On the arm64 development
machine a single unrepeated pass showed no such effect: `Process` under
ML-KEM-768 took 75 microseconds there.

The consequence for this project is that the choice of ML-KEM backing
matters far more on amd64 than the decapsulation times suggest. ADR-001
chose circl. With circl, a hop under ML-KEM-768 costs 1,362 microseconds on
this machine. With the pure Go lattice code it costs about 200, measured in
the experiment described below. The standard library's `crypto/mlkem`,
which is also pure Go, decapsulates in 45.2 and was not tried in the packet
benchmark. Whether to change the backing is the owner's decision and
nothing has been changed.

## KEM operations

Microseconds.

| Scheme | DeriveKeyPair | Encapsulate | Decapsulate |
|---|---:|---:|---:|
| ML-KEM-512 | 16.7 | 8.7 | 12.8 |
| ML-KEM-768 | 29.7 | 11.7 | 17.5 |
| ML-KEM-1024 | 47.3 | 15.9 | 23.3 |
| Kaiburr-1792 | 161.0 | 165.2 | 203.0 |
| Kaiburr-4608 | 905.9 | 904.7 | 994.7 |
| Kaiburr-6144 | 1,573.2 | 1,562.2 | 1,680.4 |
| DHKEM-secp256k1 | 30.0 | 154.1 | 116.1 |
| DHKEM-secp384k1 | 30.4 | 102.4 | 72.1 |
| DHKEM-secp256k1+ML-KEM-768 | 66.6 | 163.5 | 299.8 |
| DHKEM-secp384k1+ML-KEM-768 | 67.1 | 119.9 | 250.7 |
| DHKEM-secp384k1+ML-KEM-1024 | 85.9 | 123.7 | 313.1 |

Decapsulation is what a hop pays for each packet, encapsulation is what a
sender pays for each hop, and key derivation is what a hop on a blinded
path would pay under [ADR-005](../../adr/005-route-blinding-by-delegated-key.md),
on top of a second decapsulation.

The Kaiburr code is the unoptimized generic code. The paper's AVX2 figures
do not apply to it; see [the Kaiburr page](../schemes/kaiburr.md).

A hybrid's decapsulation is slower than the sum of its halves:
DHKEM-secp256k1+ML-KEM-768 takes 299.8 where the halves take 116.1 and
17.5. The halves' sum is what one would expect, since the combiner adds
only two short HMACs. The excess is probably the same effect as above,
with the curve arithmetic running after circl's code. That was not tested.

## Packet operations

Microseconds. The last column is `Process` divided by lightning-onion's
236.7.

| Scheme | NewPacket, 5 hops | Process, one hop | Process against lightning-onion |
|---|---:|---:|---:|
| lightning-onion v1.4.0 (classical Sphinx) | 771.2 | 236.7 | 1.0x |
| ML-KEM-512 | 410.2 | 1,024.3 | 4.3x |
| ML-KEM-768 | 546.4 | 1,362.1 | 5.8x |
| ML-KEM-1024 | 753.6 | 1,871.1 | 7.9x |
| Kaiburr-1792 | 2,251.2 | 349.1 | 1.5x |
| Kaiburr-4608 | 5,805.3 | 1,131.3 | 4.8x |
| Kaiburr-6144 | 9,100.2 | 1,820.6 | 7.7x |
| DHKEM-secp256k1 | 827.4 | 127.0 | 0.5x |
| DHKEM-secp384k1 | 615.1 | 86.5 | 0.4x |
| DHKEM-secp256k1+ML-KEM-768 | 1,317.8 | 1,685.6 | 7.1x |
| DHKEM-secp384k1+ML-KEM-768 | 1,096.7 | 1,646.5 | 7.0x |
| DHKEM-secp384k1+ML-KEM-1024 | 1,294.2 | 2,213.9 | 9.4x |

Read the rows that contain ML-KEM with the finding above in mind. They show
what this code costs on this machine as it is, not what the format costs.

Three things stand on their own. A Diffie-Hellman KEM Sphinx hop is about
half the cost of a classical Sphinx hop, because it does one scalar
multiplication where classical Sphinx does two. Kaiburr-1792, with no
assembly at all, peels a hop in 349.1, which is 1.5 times the classical
cost. And the two larger Kaiburr sets cost one to two milliseconds per hop,
nearly all of it the decapsulation.

## The packet operations with the pure Go ML-KEM

An experiment, not a benchmark in the tree. The same two loops were run
with the lattice code of `kem/lattice.go` at ML-KEM's parameters in place
of the circl-backed schemes. Three passes; the figures are medians, and the
ML-KEM-1024 `Process` passes ranged from 197 to 273.

| Scheme | NewPacket, 5 hops | Process, one hop | Process against lightning-onion |
|---|---:|---:|---:|
| ML-KEM-768, pure Go | 1,020.7 | 198.7 | 0.8x |
| ML-KEM-1024, pure Go | 1,420.5 | 263.6 | 1.1x |

On this evidence a hop under ML-KEM-768 costs about what a classical Sphinx
hop costs, once the slowdown is out of the way. The pure Go code's own
decapsulation is slower than circl's, 65.5 against 17.5, and it still comes
out six to seven times ahead for the whole hop. `NewPacket` goes the other
way, 1,020.7 against 546.4, since five slower encapsulations are not
followed by enough hashing for the slowdown to dominate.

## What this does not say

One machine, one run, a loaded host. No arm64 figures beyond a smoke run.
Nothing about memory beyond the allocation counts in the raw record. The
replay log is excluded on both sides. lightning-onion was measured through
its public API with one choice of packet filler. No code here has been
tuned, and none has had a constant-time audit, so these are costs of the
code as written and not of the schemes.
