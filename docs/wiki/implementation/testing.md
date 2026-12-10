---
title: Testing
type: implementation
updated: 2026-12-09
sources: [docs/adr/008-secp512k1-dhkem.md, packet_test.go, failure_test.go, vectors_test.go, bench_test.go, kem/kem_test.go, kem/p521_test.go, kem/lattice_test.go, kem/circl_test.go, kem/bench_test.go, testdata/bolt4-failure.json, Makefile]
---

# Testing

What each test establishes and what was actually run. There are thirty-nine
tests and two fuzz targets across two packages: sixteen tests and both fuzz
targets in the root package, and twenty-three tests in `kem`, eight of them
in `kem_test.go`, four in `p521_test.go` and eleven in `lattice_test.go`. There are also three benchmark
functions, `BenchmarkNewPacket` and `BenchmarkProcess` in the root package and
`BenchmarkKEM` in `kem`. These counts are from `grep "^func Test"`,
`grep "^func Fuzz"` and `grep "^func Benchmark"` over the `_test.go` files on
2026-12-07, after the P-521 tests were added.

## What was run

On 2026-12-05, after the ML-KEM sets moved to the lattice code, `make check`
passed. Its test step is two commands, `go test -race -count=1 ./...` and then
`go test -count=1 -cover ./...`, and the second reported 93.8% statement
coverage for the root package and 95.9% for `kem`. The command
`cmd/onionsize` has no tests and reports 0%. The two steps are separate
because the race detector and the coverage counters together made the lattice
tests exceed the ten-minute test timeout; see [execution.md](../../execution.md).
Before Kaiburr the figures were 93.3% and 90.8%, from a single command with
both flags. After Kaiburr and before the move, `kem` was at 95.6%. On
2026-12-07, after the P-521 schemes were added, `make check` passed again
with 93.8% for the root package and 95.6% for `kem`. The two error branches
in `p521Group` that follow a check `crypto/elliptic` has already made are
not reached by any test.

A 20-second fuzz run of each target found no failure: `FuzzProcess`
executed 85,599 inputs and `FuzzFrame` executed 890,332. Those runs were
made at the time of the 92.4% measurement and were not repeated after it. The command is
`go test -run xxx -fuzz FuzzProcess -fuzztime 20s .`, with the target name
changed for the second. `make fuzz` runs both for 30 seconds each.

Benchmarks were run once, on 2026-12-05; see [benchmarks](benchmarks.md).
A hand mutation pass is summarized in [the handoff](../../next.md). No
timing-leak measurement has been run.

## Root package

| Test | What it establishes |
|---|---|
| `TestPacketSizesMatchPost` | The geometry reproduces all eighteen cells of the Delving post's max-N table for ML-KEM-512, -768 and -1024 |
| `TestEndToEnd` | Under each of the seventeen schemes, routes of 1, 2, 5 and the largest tested length deliver every payload, and the sender's secrets match what each hop derives. The largest tested length is `min(20, MaxHops(...))`: 20 for most schemes, 8 for Kaiburr-4608 and 6 for Kaiburr-6144, whose 20-hop packets would exceed one Lightning message. That last case fills the routing info to the byte |
| `TestRouteMustFit` | A route that exactly fills the routing info is accepted, one byte more is `ErrRoute`, and so is an empty route |
| `TestParamsValidate` | A packet over the message limit, a missing KEM and a routing info of 40 bytes are each `ErrParams`, and a routing info of 41 bytes, the smallest that holds a frame with a nine-byte length prefix, is accepted |
| `TestTamperingIsDetected` | A bit flipped at every thirteenth byte and at the last byte is rejected, at the first hop and at the second, under ML-KEM-768, a secp384k1 hybrid and a P-521 hybrid. Wrong associated data and the wrong hop's key are `ErrHMAC` too, and so is the packet relabelled as another version at a hop that speaks that version with the same key. A private key from another scheme is `kem.ErrKeyType`, not `ErrHMAC`. `Process` handed a `Packet` built by hand repeats the checks `DecodePacket` makes: a wrong version is `ErrVersion`, and a short routing info or a long ciphertext is `ErrPacketSize` |
| `TestForwardedPacketsShareNothing` | A forwarded packet shares no ciphertext, HMAC or 16-byte routing-info window with the packet that came in |
| `TestRouterRejectsReplay` | `Router` processes a packet once, accepts a different packet on the same route, and does not log a packet that failed authentication |
| `TestMalformedFrames` | Five frames that authenticate but do not parse are `ErrFrame`, and the two largest frames that do fit are accepted |
| `TestRandomRoutes` | Property test: any route that fits is delivered, over random schemes, hop caps, hop counts, payload lengths from 0 to 400 and associated data |
| `TestVectors` | The implementation reproduces `testdata/vectors.json` byte for byte, and each recorded packet processes from its recorded key seed alone to the recorded payload, shared secret, replay tag and next packet |
| `TestSmallRoutingInfo` | At a routing info of 41 bytes, forged frames with a one-byte, a three-byte and a nine-byte length prefix that overrun it are each `ErrFrame`, and `Process` under a routing info of 40 bytes is `ErrParams` |
| `TestPaddingIsRandom` | The routing info a one-hop route leaves unused reaches the final hop as bytes that differ between two random sources and are not all zero |
| `TestFailureRoundTrip` | A failure from each of five hops, at four message lengths from empty to 1,000 bytes, is attributed to the right hop, messages of up to 256 bytes give one packet length, and a corrupted failure is attributed to no hop |
| `TestFailureSizes` | A failure message of 65,536 bytes and a failure packet of 35 bytes are each `ErrFailureSize` |
| `TestMalformedFailureIsAttributed` | A failure that a hop authenticates but whose length field overruns the packet returns that hop's index together with `ErrFailureSize` |
| `TestFailureMatchesBOLT4` | The failure path reproduces BOLT 4's "Returning Errors" vector in `testdata/bolt4-failure.json` byte for byte: a 320-byte message with 704 bytes of padding, and the packet after each of five hops. Attribution data is omitted |
| `FuzzProcess` | No input other than the one valid packet is accepted, and nothing panics |
| `FuzzFrame` | Arbitrary bytes as the plaintext of an authenticated packet, at routing-info sizes from 41 to 296 bytes, are either accepted or `ErrFrame`, and nothing panics |

Every route test goes through `walk`, a helper that serializes the packet
with `Encode` and parses it with `DecodePacket` between hops, so the wire
encoding is exercised on every hop of every test.

`TestMalformedFrames` and `TestSmallRoutingInfo` use a helper, `forge`,
which plays a sender that authenticates garbage: it encapsulates honestly,
encrypts chosen plaintext as the routing info and computes a valid HMAC.
`FuzzFrame` does the same inline. That is the only way to reach the frame
parser with bad input, since parsing happens after authentication.

## Package `kem`

| Test | What it establishes |
|---|---|
| `TestWireSizes` | Public key and ciphertext sizes of all seventeen schemes equal the published values, and `ByName` finds each |
| `TestRoundTrip` | For every scheme: decapsulation recovers the secret, key derivation and encapsulation are deterministic in their seeds, a public key survives its encoding, and a new seed gives a new ciphertext and secret |
| `TestCiphertextBinding` | No single-bit change to a ciphertext decapsulates to the original secret. Every byte is tried for ciphertexts up to 256 bytes, every 37th for longer ones |
| `TestRejectsBadInput` | Wrong seed, key and ciphertext lengths are rejected with `ErrSeed`, `ErrPublicKey` and `ErrCiphertext`, and a key from another scheme is `ErrKeyType` |
| `TestDHKEMRejectsInvalidPoints` | All four curve schemes refuse an encoding that is not a point, refuse a public key 32 bytes longer than their own encoding (65 bytes for secp256k1), and refuse the zero and all-ones scalars with `ErrSeed` |
| `TestP521KnownAnswer` | The P-521 group reproduces RFC 5903's 521-bit test vector: both public keys and the shared x-coordinate |
| `TestP521CompressedEncoding` | P-521 public keys equal the standard library's compressed encoding of the same key, over 32 seeds that include both parities of y |
| `TestP521ScalarMask` | The seven high bits of a P-521 seed are ignored for key derivation and encapsulation, and the group order is still rejected |
| `TestP521RejectsInvalidPoints` | The uncompressed prefix, a zero prefix, x equal to the field prime, x with no point on the curve, and a 133-byte uncompressed key are refused as public keys and as ciphertexts |
| `TestHybridNeedsBothHalves` | Splicing halves of two valid hybrid ciphertexts gives a secret that matches neither |
| `TestMLKEMMatchesStdlib` | ML-KEM-768 and -1024, now running on the lattice code, agree with `crypto/mlkem` on keys and secrets across twenty seeds, in both directions |
| `TestMLKEMRejectsUnreducedKey` | The FIPS 203 modulus check on public keys is enforced |
| `TestFieldReduce` | The Barrett reduction is right on every input it can be given, every value below 2q^2 |
| `TestCompress` | Compression and decompression equal the formulas of FIPS 203 section 4.2.1 evaluated with plain division, for every field element and every width in use |
| `TestNTT` | The inverse transform undoes the transform, and multiplication in the NTT domain equals a schoolbook product reduced modulo X^256 + 1 |
| `TestBitPacking` | Every width round-trips, and the bit order of the 12-bit encoding is pinned on a small example |
| `TestGenericMatchesMLKEM` | The three exported ML-KEM sets, which are the generic lattice code, give the same public keys, ciphertexts, secrets and rejection secrets as circl (50 seeds each) and, for ML-KEM-768 and -1024, as `crypto/mlkem` (10 seeds each). It is the only check on ML-KEM-512 and its eta = 3 sampler |
| `TestKaiburrNoise` | Feeding the f(t) sampler every t-bit pattern once gives exactly the distribution the paper defines, and fixed patterns pin the bit order to the paper's formula |
| `TestKaiburrParameters` | Each set's rank, noise and sizes equal the paper's Table 2, and the sampled noise stays in the range the failure analysis assumes |
| `TestKaiburrRejectsUnreducedKey` | A Kaiburr public key with a coefficient of q or more is rejected on parse |
| `TestKaiburrUnreducedCiphertext` | A ciphertext with a coefficient of q or more is not accepted as an encoding of the same secret, and decapsulates to the rejection secret |
| `TestKaiburrRankSeparation` | One seed gives unrelated public seeds at different ranks, so the rank is bound into key generation |
| `TestKaiburrMatchesReference` | For each set, the SHA-256 of the first 100 iterations of output equals that of the authors' reference C program, built for k = 7, 18 and 24. See [the source page](../sources/kaiburr-reference-code.md) |

## What the tests do not show

They do not show security. A passing tamper test says single-bit flips are
caught, not that forgery is infeasible. See
[security properties](../concepts/security-properties.md).

They do not cross-check the packet format against another implementation,
because none exists. The [test vectors](test-vectors.md) for it are
self-generated. The suite has three external references: the standard
library's ML-KEM and circl (a test-only dependency), which check the ML-KEM
sets and so the code shared with Kaiburr, but not its noise sampler; the authors' reference C program, which checks the
Kaiburr sets for the first 100 of its 10,000 iterations; and BOLT 4's
failure-message vector, which covers the failure path and the key derivation
and stream cipher it shares with the packet code.

No test asserts that `Router` leaves a packet that authenticates but fails
to parse out of the replay log. That is read from the code; see
[replay protection](../concepts/replay-protection.md).

The lattice code, which now carries all six lattice schemes, has had no constant-time audit. Its speed is measured in [benchmarks](benchmarks.md). The Lean
library `PqKaiburr` proves some of its arithmetic equal to formulas; see
[the Kaiburr page](../schemes/kaiburr.md) for exactly what.

The coverage figures count statements, not branches. The uncovered remainder
has not been itemized on this page.

For how verification is expected to be done before work lands, see
[execution.md](../../execution.md).
