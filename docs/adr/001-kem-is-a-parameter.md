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

## Addendum, 2026-12-05: circl's cost on amd64

The decision to back ML-KEM with circl was taken before anything was
measured. The first benchmark run
([benchmarks](../wiki/implementation/benchmarks.md)) found that on an Intel
machine HMAC-SHA256 runs about forty times slower after circl's ML-KEM
code, so that a hop under ML-KEM-768 costs 1,362 microseconds with circl
and about 200 with the pure Go lattice code that now exists in
`kem/lattice.go`. The cause is inferred, not confirmed. This does not
change the decision. It records that the consequence "circl is the faster
choice" does not hold for a whole hop on that machine, and that the backing
is now an open question for the owner.

## Addendum, 2026-12-05: superseded in part by ADR-006

The owner moved the ML-KEM sets off circl the same day. See
[ADR-006](006-ml-kem-on-the-lattice-code.md). The rest of this record
stands.
