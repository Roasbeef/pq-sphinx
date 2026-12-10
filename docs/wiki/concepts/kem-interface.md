---
title: The KEM interface
type: concept
updated: 2026-12-09
sources: [docs/adr/008-secp512k1-dhkem.md, kem/kem.go, kem/mlkem.go, kem/dhkem.go, kem/hybrid.go, kem/lattice.go, kem/kaiburr.go, kem/sizes.go, params.go, packet.go, process.go, docs/raw/2026-12-05-owner-direction.md]
---

# The KEM interface

The owner asked that the code be shaped "such thta we can easily swap out the
base ML-KEM" for [Kaiburr](../schemes/kaiburr.md)
([owner direction](../sources/owner-direction.md)). The seam that makes that
possible is `kem.Scheme` in `kem/kem.go`. This page describes it and what
adding a scheme takes.

## The contract

A `Scheme` reports its name and four sizes, and does four things:

| Method | Role |
|---|---|
| `Name` | Stable identifier, such as `ML-KEM-768` |
| `PublicKeySize`, `CiphertextSize` | The two sizes that reach the wire |
| `KeySeedSize`, `EncapSeedSize` | Lengths of the seeds below |
| `DeriveKeyPair(seed)` | Deterministic key generation |
| `ParsePublicKey(bytes)` | Decode and validate a public key |
| `Encapsulate(pk, seed)` | Deterministic encapsulation, returning ciphertext and secret |
| `Decapsulate(sk, ct)` | Recover the secret |

The secret is always `[32]byte`. Keys are opaque: a `PublicKey` only has
`Bytes`, and a `PrivateKey` only has `Public`.

Every scheme is deterministic in its seeds. Randomness enters through two
package-level helpers, `GenerateKey` and `Encapsulate`, which read the seed
from an `io.Reader`. Keeping randomness outside the scheme is what lets the
[test vectors](../implementation/test-vectors.md) be reproduced from a single
SHAKE-256 stream.

The doc comment on `Scheme` states two requirements that the type system
cannot check: implementations must be safe for concurrent use, and must be
IND-CCA2 secure.

## What the packet code uses

The root package touches the interface in three places. `NewPacket` calls
`kem.Encapsulate` once per hop. `Process` calls `Decapsulate` once. And
`params.go`, `packet.go` and `process.go` read `CiphertextSize` to lay out
the packet. That is the whole surface. Nothing in the root package names a
concrete scheme outside its tests.

A scheme's ciphertext size is the only property that changes the packet
geometry. Its public key size matters to gossip and to whoever stores node
keys, but not to the onion.

## What is behind it today

Fourteen schemes implement the interface, listed by `kem.All()` in this order:

| Scheme | File | Backing |
|---|---|---|
| [ML-KEM-512, -768, -1024](../schemes/ml-kem.md) | `kem/mlkem.go` | `latticeScheme`, with the FIPS 203 parameters for each set |
| [Kaiburr-1792, -4608, -6144](../schemes/kaiburr.md) | `kem/kaiburr.go`, `kem/lattice.go` | `latticeScheme`, a rank-generic ML-KEM with pluggable noise samplers and compression widths. The three ML-KEM sets in `kem/mlkem.go` are built on it as well |
| [DHKEM-secp256k1, DHKEM-secp384k1, DHKEM-secp512k1, DHKEM-P521](../schemes/dhkem.md) | `kem/dhkem.go` | `dhkem`, generic over a small `dhGroup` interface |
| [Seven hybrids](../schemes/hybrids.md) | `kem/hybrid.go` | `hybrid`, which combines any two `Scheme` values |

`TestEndToEnd` in the root package runs the packet code under all seventeen, at
four route lengths each, which is the evidence that the seam holds: schemes
with 33-byte and 1,616-byte ciphertexts, with explicit and implicit rejection,
go through the same code.

## Adding a scheme

There are three routes, in increasing order of work.

If the scheme is Diffie-Hellman over some group, implement the five methods
of `dhGroup` and wrap it in `dhkem`.

Otherwise implement `Scheme` directly. Kaiburr took this route: a Go
implementation of ML-KEM generalized to module rank 7, 18 or 24, with the
`f(t)` sampler and uncompressed ciphertexts. Its KeyGen, Encaps and Decaps
have the same shape as ML-KEM's, and no method of the interface changed.
A new lattice parameter set of the same shape is a new `latticeScheme` value
in `kem/mlkem.go` or `kem/kaiburr.go`: give it a name, a module rank, the noise
samplers for the secret and for the encryption errors, and the two compression
widths. The ML-KEM sets are defined this way. A KEM from a library can be
wrapped in a test-only adapter like `circlScheme` in `kem/circl_test.go`, to
check the in-repo code against it; nothing outside tests wraps a library KEM
now. See [the Kaiburr page](../schemes/kaiburr.md) for the
implementation and how it is checked.

In each case the scheme also has to be added to `All()` to be found by
`ByName`, and to the size table in `TestWireSizes`, which fails if the two
lists differ in length.

## Size records

`kem.Sizes` in `kem/sizes.go` describes a scheme by name, public key size and
ciphertext size only. `kem.SizesOf` reads one from an implemented scheme, and
`Sizes.Plus` adds two records the way `NewHybrid` concatenates two schemes.
The [size tooling](packet-sizes.md) uses them to print the three
Kaiburr hybrids, which are not in `kem.All()`, without building them.

## Things the interface does not handle

A key from one scheme passed to another returns `ErrKeyType`. The check is on
the concrete Go type and scheme pointer, tested by `TestRejectsBadInput`.

The interface has no notion of a scheme identifier on the wire. A packet does
not say which KEM it uses. See [packet format](packet-format.md).
