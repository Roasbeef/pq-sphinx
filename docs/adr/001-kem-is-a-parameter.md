# ADR-001: The KEM is a parameter with seed-driven operations

Date: 2026-12-05. Status: accepted.

## Context

The project starts from ML-KEM, but the owner wants to be able to swap the
base scheme for Kaiburr (eprint 2026/2730) to buy security margin, and to
keep classical-plus-lattice hybrids available, including one over
secp384k1. The packet size tables show the choice of scheme is also a
choice of maximum route length, so it will stay open for a while.

Kaiburr keeps ML-KEM's KeyGen, Encaps and Decaps interface and changes the
module rank, the noise distribution and ciphertext compression. From the
outside it differs from ML-KEM only in its sizes.

## Decision

The root package depends on `kem.Scheme` and on nothing scheme-specific. The
interface exposes sizes, `DeriveKeyPair(seed)`, `ParsePublicKey`,
`Encapsulate(pk, seed)` and `Decapsulate`. The shared secret is fixed at 32
bytes.

Both key derivation and encapsulation take explicit seeds. Randomness enters
through an `io.Reader` in the helpers `kem.GenerateKey` and
`kem.Encapsulate`.

ML-KEM is backed by `github.com/cloudflare/circl`, not `crypto/mlkem`.

## Consequences

Swapping the scheme is a change to one `Params` field. A new scheme is one
type and one entry in `kem.All`, after which the table-driven tests cover it
end to end.

Test vectors are reproducible, because nothing reads randomness the test
does not control.

A caller that reuses an encapsulation seed gets a repeated ciphertext. The
interface cannot prevent that; the helpers that read from an `io.Reader` are
the intended entry points.

Mixed-scheme routes are ruled out, since a packet has one ciphertext size.

## Considered and not done

**`crypto/mlkem`.** It is the more conservative implementation, but it has
no ML-KEM-512 and its derandomized encapsulation lives in a package marked
for testing. Using it would have meant two code paths. Instead,
`TestMLKEMMatchesStdlib` checks the circl backing against it for the 768 and
1024 sets: same seed, same public key, and each decapsulates the other's
ciphertexts.

**An interface with keyed blinding as an optional capability.** That would
let a classical or isogeny scheme keep Sphinx's compact header. It adds a
second packet format for schemes nobody proposes to deploy.

**Implementing Kaiburr now.** There is no Go implementation and no access
yet to the authors' known-answer tests. `kem.Sizes` records its footprint so
the size analysis can proceed.
