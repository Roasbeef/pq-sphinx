# ADR-006: ML-KEM runs on the generic lattice code

Date: 2026-12-05. Status: accepted. Supersedes the part of ADR-001 that
backed ML-KEM with circl.

## Context

ADR-001 backed the three ML-KEM sets with circl, because it covers
ML-KEM-512 and offers derandomized encapsulation, and the standard
library's `crypto/mlkem` offers neither. Since then the repository gained
its own rank-generic ML-KEM for Kaiburr, in `kem/lattice.go`.

The first benchmark run showed that on an Intel machine a hop under
circl's ML-KEM-768 cost 1,362.1 microseconds, of which the decapsulation
was 17.5. HMAC-SHA256 ran about forty times slower after circl's code. The
cause was inferred to be AVX2 assembly that leaves the upper vector state
set, and was not confirmed. See
[benchmarks](../wiki/implementation/benchmarks.md).

## Decision

`MLKEM512`, `MLKEM768` and `MLKEM1024` are `latticeScheme` values. The
lattice code gained the eta = 3 sampler and a second noise parameter, which
ML-KEM-512 needs and no other set uses. circl stays in the module as a test
dependency: the tests check each of the three sets against circl on public
keys, ciphertexts, secrets and rejection secrets, and the two larger sets
against `crypto/mlkem`.

## Consequences

On the benchmark machine a hop under ML-KEM-768 costs 129.7
microseconds, down from 1,362.1, and a hop under DHKEM-secp256k1+ML-KEM-768
costs 246.9, down from 1,685.6. Building a five-hop packet under
ML-KEM-768 costs 730.9, up from 546.4.

The keys, ciphertexts and secrets are the same bytes as before, since the
lattice code matches circl. `testdata/vectors.json` did not change and
`TestVectors` passes against it.

Every lattice scheme in the repository now runs on one implementation that
this project wrote. It has had no constant-time audit and no review by
anyone who maintains a cryptographic library. With circl that risk covered
only the Kaiburr sets. This is the cost of the decision.

The root package still imports no concrete KEM. `kem` no longer imports
circl outside its tests.

## Considered and not done

**Keeping circl and clearing the vector state after each call.** That
needs assembly in this repository, and rests on a cause that was inferred
and not confirmed.

**The standard library's `crypto/mlkem`.** Pure Go and maintained, and its
decapsulation was measured at 45.2 microseconds against the lattice code's
64.8. It has no ML-KEM-512 and no derandomized encapsulation, which the
test vectors and the `Scheme` interface rely on.

**Reporting the slowdown to circl and waiting.** Not done yet, and still
worth doing. Nobody has checked whether it is already known there.

## Addendum, 2026-12-05: the cause, and a vector experiment

Later the same day, vector code written with Go's `simd/archsimd` package
for this repository's own transform showed the same slowdown (a hop under
ML-KEM-768 at 1,390.0 microseconds), and clearing the upper halves of the
vector registers at the end of each vector routine removed it. So the
mechanism the decision rested on exists on the benchmark machine. circl's
assembly has still not been read, and nothing has been reported to circl.

The same experiment measured what vector code would give the lattice code:
about two thirds of the time for a KEM operation, 7 to 26 percent less
for a hop. It was not merged; the reasons are in
[benchmarks](../wiki/implementation/benchmarks.md). The decision above
stands unchanged.
