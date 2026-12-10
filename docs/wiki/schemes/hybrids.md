---
title: The hybrid schemes
type: scheme
updated: 2026-12-09
sources: [docs/adr/007-p521-dhkem.md, docs/adr/008-secp512k1-dhkem.md, kem/hybrid.go, kem/sizes.go, kem/kem_test.go, cmd/onionsize/main.go, docs/raw/2026-12-05-owner-direction.md, docs/raw/2026-12-05-eprint-papers.md]
---

# The hybrid schemes

A hybrid pairs a classical [Diffie-Hellman KEM](dhkem.md) with a lattice KEM
so that breaking the result requires breaking both. The combiner is on the
[hybrid KEMs](../concepts/hybrid-kems.md) page. This page lists the pairings.

## Implemented

Seven hybrids are defined in `kem/hybrid.go` and returned by `kem.All()`:

| Go name | Scheme name | Public key | Ciphertext |
|---|---|---:|---:|
| `Secp256k1MLKEM768` | DHKEM-secp256k1+ML-KEM-768 | 1,217 | 1,121 |
| `Secp384k1MLKEM768` | DHKEM-secp384k1+ML-KEM-768 | 1,232 | 1,136 |
| `Secp384k1MLKEM1024` | DHKEM-secp384k1+ML-KEM-1024 | 1,616 | 1,616 |
| `Secp512k1MLKEM768` | DHKEM-secp512k1+ML-KEM-768 | 1,248 | 1,152 |
| `Secp512k1MLKEM1024` | DHKEM-secp512k1+ML-KEM-1024 | 1,632 | 1,632 |
| `P521MLKEM768` | DHKEM-P521+ML-KEM-768 | 1,251 | 1,155 |
| `P521MLKEM1024` | DHKEM-P521+ML-KEM-1024 | 1,635 | 1,635 |

Sizes are pinned by `TestWireSizes`. In each, the classical half comes
first in every concatenation: public key, ciphertext, key seed and
encapsulation seed.

The comment on `All()` says these are the pairings the specification names,
not every possible combination. `NewHybrid` will build any other pairing on
request.

`Secp256k1MLKEM768` uses the curve Lightning already has, so a node's
existing identity key could in principle serve as the classical half. Whether
it should is part of the key-reuse question in
[open questions](../open-questions.md).

The two P-521 hybrids were added on 2026-12-07 because a proposal for a
Bitcoin base-layer cryptography upgrade picks P-521 as its curve
([ADR-007](../../adr/007-p521-dhkem.md)). Their classical half is the only
one with a constant-time claim, which comes from the Go standard library.

The two secp512k1 hybrids were added on 2026-12-09 at the owner's request
([ADR-008](../../adr/008-secp512k1-dhkem.md)). Their classical half is
experimental like the secp384k1 one, with no constant-time claim and no
outside review. They have no test vector and no benchmark.

## Sized but not implemented

`cmd/onionsize` also prints rows for hybrids whose lattice half is
[Kaiburr](kaiburr.md), computed with `Sizes.Plus`:

| Scheme | Public key | Ciphertext |
|---|---:|---:|
| DHKEM-secp256k1+Kaiburr-1792 | 2,753 | 3,105 |
| DHKEM-secp384k1+Kaiburr-1792 | 2,768 | 3,120 |
| DHKEM-secp384k1+Kaiburr-4608 | 6,992 | 7,344 |

These numbers are from the tool's output on 2026-12-05. The Kaiburr schemes
are now implemented, so nothing prevents `NewHybrid` from building these
three. They are not built because they are not in `kem.All()`, and so no
test runs a packet through them. The reason they are sized only is that
nobody has added them, not that something is missing. Whether to add them is
not decided.

## What a hybrid costs

In bytes, one curve point per hop: 33, 48 or 67 on top of the lattice
ciphertext. See [packet sizes](../concepts/packet-sizes.md).

In time, one scalar multiplication for the sender per hop to encapsulate
(two, counting the ephemeral public key) and one for each hop to decapsulate.
Nothing here has been benchmarked.

## What a hybrid buys

Against a classical attacker, the hybrid holds even if the lattice half is
broken outright, as long as the curve's discrete log is hard. Against a
quantum attacker, the classical half contributes nothing, and the hybrid is
exactly as strong as its lattice half. The Kaiburr paper makes the same point
about X25519 hybrids in its introduction.

So the hybrid is a hedge against lattice cryptanalysis and implementation
bugs during the years before a large quantum computer exists. The owner's
phrase for the goal is to "keep the hybrid dream alive"
([owner direction](../sources/owner-direction.md), spelling normalized). The
Delving post, according to a fetch of the full text, says the onion is the
one layer that cannot be hybridized gradually through optional fields the way
other layers can, which is why the choice has to be made in the packet
format.

## A different kind of hybrid

The Kaiburr paper argues for pairing two post-quantum schemes with different
assumptions, specifically Kaiburr with FrodoKEM, to hedge structured against
unstructured lattices. That is not what the hybrids here do, and FrodoKEM's
ciphertexts, at 9,720 bytes and up, would not fit a useful number of hops. It
is recorded here because `NewHybrid` could express it.
