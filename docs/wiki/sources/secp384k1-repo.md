---
title: "Source: the secp384k1 repository"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-owner-direction.md, kem/dhkem.go, go.mod]
---

# Source: the secp384k1 repository

`github.com/Roasbeef/secp384k1`, the owner's own project, read on 2026-12-05
at commit `9c16770`. It is a dependency of this module, pinned in `go.mod` at
that commit, and it supplies the curve behind
[DHKEM-secp384k1](../schemes/dhkem.md). It is not copied into `docs/raw/`;
the repository itself is the source. Everything below is from its README and
its Go documentation.

## What it is

A 384-bit analogue of secp256k1: the curve `y² = x³ + 7` over the prime
`p = 2^384 - 225114369`, with prime group order, cofactor one, and the same
endomorphism libsecp256k1 uses for its GLV speedup. SEC 2 never defined a
curve by this name; the README calls it a working name. The repository holds
the parameter search, Lean proofs about the parameters and the limb
arithmetic, and a pure Go implementation with BIP340-style Schnorr
signatures. It has its own wiki, built on the same pattern as this one.

Field elements and scalars are 48 bytes. Public keys are x-only, 48 bytes.

The README's benchmark table, measured by that project on an Apple M4 Max,
gives 38.8 microseconds for a variable-base scalar multiplication with GLV,
against 226.4 microseconds for the Go standard library's constant-time P-384.
Those figures were not re-measured here.

## Its own warnings

The README says the curve "has had no outside review", that it falls to
Shor's algorithm like every elliptic curve, that the signing path is written
to be constant time but nobody has measured it, and: "Don't use it for real
keys."

Its `AGENTS.md` goes further and says none of the code is constant time. The
Go documentation for `ScalarMult`, the routine this repo's decapsulation
uses, says it runs "in variable time".

## How this repo uses it

`secp384k1Group` in `kem/dhkem.go` calls four things: `Scalar.SetBytes` to
decode and range-check a scalar, `ScalarBaseMult` to derive a public point,
`AffinePoint.LiftX` to recover a point from its x-coordinate, and
`ScalarMult` for the Diffie-Hellman step. It does not use the package's
`PrivateKey`, `PublicKey` or Schnorr code.

## Why it is here

The owner pointed to the repository on 2026-12-05 with the remark recorded
verbatim in [owner direction](owner-direction.md). In paraphrase: a larger
curve would give extra room against a claimed speedup in computing
elliptic-curve discrete logs, and so keep the hybrid construction worthwhile.
That claim has
no source yet and is listed in [open questions](../open-questions.md).

One thing can be said without the source. The hybrid's classical half matters
only against attackers without a large quantum computer, as the
[hybrids page](../schemes/hybrids.md) explains. A larger curve raises the
cost of classical attacks and of any attack whose cost grows with the curve
size. It does not make the classical half post-quantum.

## Consequences for this repo

DHKEM-secp384k1 and the two hybrids built on it inherit every warning above.
They are experimental. The secp256k1 hybrid does not depend on this
repository.
