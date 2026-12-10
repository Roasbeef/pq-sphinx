---
title: Code map
type: implementation
updated: 2026-12-09
sources: [params.go, crypto.go, packet.go, process.go, failure.go, bench_test.go, kem/bench_test.go, kem/circl_test.go, kem/kem.go, kem/mlkem.go, kem/dhkem.go, kem/hybrid.go, kem/lattice.go, kem/kaiburr.go, kem/sizes.go, cmd/onionsize/main.go, go.mod, docs/formal/lean/gen/main.go]
---

# Code map

Every Go file in the module and what it holds, as of 2026-12-05. The module
is `github.com/roasbeef/pq-sphinx`, on Go 1.27.3 per `go.mod`. For diagrams
of the same structure see the [architecture document](../../architecture.md).

## Root package `pqsphinx`

The packet format. It imports `kem` and never names a concrete scheme outside
tests.

| File | Contents |
|---|---|
| `params.go` | Package documentation. `Params` (version, KEM, routing-info size) with `Validate`, which enforces the message limit and a 41-byte routing-info floor, and `PacketSize`. The sizing functions `RoutingInfoSize`, `PacketSize`, `MaxHops`. Constants `HMACSize` (32), `DefaultFrameSize` (132), `MaxPacketSize` (65,533) |
| `crypto.go` | `SharedSecret`, the key labels, `deriveKey`, the ChaCha20 helpers `newStream` and `keystream`, `xorBytes`, `packetHMAC`, and the BigSize codec |
| `packet.go` | `Hop`, `Packet` with `Encode`, `DecodePacket`, `frameSize`, `generateFiller`, and `NewPacket` |
| `process.go` | `Process`, `Processed`, `ReplayTag`, the `ReplayLog` interface, `MemoryReplayLog`, and `Router` |
| `failure.go` | `EncryptError`, `WrapError`, `DecryptError`, and `FailureDataSize` (256), the minimum length of failure message plus padding |

The three entry points are `NewPacket` for a sender, `Process` (or
`Router.Process`) for a hop, and the three failure functions for the return
path. Concept pages: [packet format](../concepts/packet-format.md),
[filler](../concepts/filler.md), [key schedule](../concepts/key-schedule.md),
[replay protection](../concepts/replay-protection.md),
[failure messages](../concepts/failure-messages.md).

Errors are sentinel values meant for `errors.Is`: `ErrParams`, `ErrRoute`,
`ErrPacketSize`, `ErrVersion`, `ErrHMAC`, `ErrFrame`, `ErrReplay`,
`ErrFailureSize`, `ErrFailureOrigin`. `Process` also passes through errors
from the `kem` package other than `kem.ErrCiphertext`, which it reports as
`ErrHMAC`. The `kem` errors are `ErrKeyType`, `ErrSeed`, `ErrPublicKey` and
`ErrCiphertext`.

## Package `kem`

The KEM seam and everything behind it. See
[the KEM interface](../concepts/kem-interface.md).

| File | Contents |
|---|---|
| `kem/kem.go` | The `Scheme`, `PublicKey` and `PrivateKey` interfaces, `SharedSecretSize`, the error values, the randomized helpers `GenerateKey` and `Encapsulate`, and the registry `All` and `ByName` |
| `kem/mlkem.go` | `MLKEM512`, `MLKEM768` and `MLKEM1024`, each a `latticeScheme` value (rank 2, 3 or 4). See [ML-KEM](../schemes/ml-kem.md) |
| `kem/dhkem.go` | `DHKEMSecp256k1`, `DHKEMSecp384k1`, `DHKEMSecp512k1`, `DHKEMP521`, the generic `dhkem`, the `dhGroup` interface and its four implementations. See [DHKEM](../schemes/dhkem.md) |
| `kem/hybrid.go` | `NewHybrid`, the `hybrid` type with its `combine` function, and the seven named hybrids. See [hybrids](../schemes/hybrids.md) |
| `kem/lattice.go` | `latticeScheme`, ML-KEM (FIPS 203) with the module rank, the noise sampler and the compression widths as parameters, with the field arithmetic, NTT, bit packing, the `cbd2` and `cbd3` samplers and the f(t) sampler it needs. It carries all six lattice schemes |
| `kem/kaiburr.go` | `Kaiburr1792`, `Kaiburr4608` and `Kaiburr6144`, each a `latticeScheme` at rank 7, 18 or 24. See [Kaiburr](../schemes/kaiburr.md) |
| `kem/sizes.go` | `Sizes`, `SizesOf` and `Sizes.Plus`, which `cmd/onionsize` uses for the Kaiburr hybrids that are sized but not built |

## Command `cmd/onionsize`

One file, `main.go`. It prints the two markdown tables on the
[packet sizes](../concepts/packet-sizes.md) page. The first has two ratio
columns, the per-hop size against a 65-byte legacy hop and against a
132-byte TLV hop. It has no flags and no tests. Its three constants are today's onion size (1,366), the non-onion part
of `update_add_htlc` (84) and the message limit (65,535).

## Command `docs/formal/lean/gen`

One file, `main.go`. It writes `docs/formal/lean/PqSphinxVectors/Data.lean`
from `testdata/vectors.json`: each hop's payload and packet fields, and the
hop's ChaCha20 `rho` keystream as far as the [Lean model](../../formal/lean/README.md)
reads it, derived from the recorded shared secret by re-implementing
`deriveKey`. `make lean-vectors` runs it, and `make lean` checks that its
output is current. It imports nothing from this module.

## Tests and data

| File | Contents |
|---|---|
| `packet_test.go` | Test helpers, the packet tests, the property test and the two fuzz targets, `FuzzProcess` and `FuzzFrame` |
| `failure_test.go` | Failure-path tests, including the check against BOLT 4's vector |
| `vectors_test.go` | Test vector generation and verification |
| `bench_test.go` | `BenchmarkNewPacket` and `BenchmarkProcess`. `make bench` runs them. See [benchmarks](benchmarks.md) |
| `kem/kem_test.go` | Tests for every scheme |
| `kem/p521_test.go` | P-521 tests: the RFC 5903 known answer, the compressed encoding, the seed mask and invalid points |
| `kem/lattice_test.go` | Tests of the lattice code, including `TestGenericMatchesMLKEM` and the Kaiburr checks |
| `kem/bench_test.go` | `BenchmarkKEM`, which times `DeriveKeyPair`, `Encapsulate` and `Decapsulate` for every scheme |
| `kem/circl_test.go` | `circlScheme`, an adapter from `kem.Scheme` to circl's ML-KEM, and `circlMLKEM512`, `circlMLKEM768` and `circlMLKEM1024`. Test-only: the reference the ML-KEM sets are checked against |
| `testdata/vectors.json` | Four committed vectors |
| `testdata/bolt4-failure.json` | BOLT 4's "Returning Errors" test vector, with its attribution data omitted |

See [testing](testing.md) and [test vectors](test-vectors.md).

## Dependencies

From `go.mod`:

| Module | Version | Used for |
|---|---|---|
| `github.com/cloudflare/circl` | v1.6.3 | Test-only reference for ML-KEM (`kem/circl_test.go`) |
| `github.com/decred/dcrd/dcrec/secp256k1/v4` | v4.4.1 | secp256k1 |
| `github.com/roasbeef/secp384k1` | pseudo-version at `9c16770ffa0e` | secp384k1 |
| `github.com/roasbeef/finneycurves` | pseudo-version `v0.0.0-20261206222006-41a059df9452` (commit `41a059d`) | secp512k1, its `secp512k1` subpackage |
| `golang.org/x/crypto` | v0.58.0 | ChaCha20, and SHAKE-256 in tests |
| `github.com/stretchr/testify` | v1.12.1 | Test assertions |
| `pgregory.net/rapid` | v1.3.0 | Property testing |

The standard library supplies HMAC, SHA-256 and, in one test, `crypto/mlkem`
as a reference.

## What is not in the code

There is no persistent replay log, no blinded-path
or trampoline support, no onion-message variant and no logging. The
[open questions](../open-questions.md) page says why for each.
