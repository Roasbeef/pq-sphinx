---
title: Hybrid KEMs
type: concept
updated: 2026-12-08
sources: [docs/formal/lean/PqSphinx/Kem.lean, docs/formal/easycrypt/README.md, kem/hybrid.go, kem/dhkem.go, kem/kem_test.go, docs/raw/2026-12-05-eprint-papers.md]
---

# Hybrid KEMs

A hybrid KEM runs two KEMs side by side and derives one secret from both, so
that the result stays secure if either one does. Here the pairing is a
classical Diffie-Hellman KEM with a lattice KEM. This page covers the two
constructions that make that work, as coded in `kem/hybrid.go` and
`kem/dhkem.go`. The concrete pairings are on the
[hybrids page](../schemes/hybrids.md).

## Turning Diffie-Hellman into a KEM

A hybrid of KEMs needs both halves to be KEMs. `dhkem` in `kem/dhkem.go`
adapts a Diffie-Hellman group. Its doc comment identifies it as the hashed
ElGamal construction of section 5.1 of Stainton's paper.

To encapsulate, the sender treats the seed as an ephemeral private scalar
`e`, computes the ephemeral public point `E = e*G` and the Diffie-Hellman
value `e*P` for the recipient's point `P`. The ciphertext is `E`. The secret
is

```text
SHA-256( "pq-sphinx/dhkem/" || group name || x(e*P) || P || E )
```

where `x()` is the encoded x-coordinate and `P` and `E` are in their wire
encodings. To decapsulate, the recipient validates `E`, computes `sk*E` and
hashes the same inputs. Every input has a fixed length for a given group, so
plain concatenation is unambiguous.

Stainton's Algorithm 18 hashes the Diffie-Hellman value with both public
keys. The code adds the domain label and uses SHA-256 directly where the
paper says PRF.

Hashing both public keys into the secret is what gives the adapter a chance
at chosen-ciphertext security. The paper says only that "special care" is
needed for the adapter to have semantic security and gives no proof. This
repo has none either.

## The combiner

`hybrid` in `kem/hybrid.go` concatenates everything: public key, ciphertext,
key seed and encapsulation seed are each the first scheme's bytes followed by
the second's. The secret comes from `combine`:

```text
ct = ct1 || ct2
ss = HMAC-SHA256(key = ss1, "pq-sphinx/hybrid/" || name || 0x01 || ct)
 XOR HMAC-SHA256(key = ss2, "pq-sphinx/hybrid/" || name || 0x02 || ct)
```

This is the split-key PRF combiner of Giacon, Heuer and Poettering, "KEM
Combiners" (ePrint 2018/024), which Stainton's paper cites as reference [3]
and uses. That paper's result, as Stainton summarizes it, is that with a
security-preserving combiner the hybrid is IND-CCA2 if at least one component
is. The KEM Combiners paper itself has not been ingested into this wiki, so
the claim rests on Stainton's summary.

The code implements the general form of that combiner, with HMAC-SHA256 as
the PRF. It is not a byte-for-byte copy of Stainton's Algorithm 16, which is
a two-KEM instance of the same paper's construction written differently,
and neither this page nor the specification claims the two match. His
version feeds each PRF the *other* KEM's ciphertext:
`PRF(ss1 || ct2) XOR PRF(ss2 || ct1)`. The code feeds each PRF *both*
ciphertexts, which is the shape of his three-KEM Algorithm 17 and of the
general construction. It also keys HMAC with the secret where the paper
writes a hash of a concatenation, and adds an index byte so the two PRF
instances are distinct functions.

## What is tested

`TestHybridNeedsBothHalves` takes two valid ciphertexts for one hybrid key and
splices them, first half of one with second half of the other, both ways.
Each splice decapsulates without error to a secret that matches neither
original. So the secret depends on both halves.

`TestCiphertextBinding` flips single bits across the hybrid ciphertexts and
confirms that none decapsulates to the original secret.

Neither test says anything about the security claim. That a break of one
half leaves the hybrid secure is the combiner's theorem. Since 2026-12-08 it
is machine checked twice, in [EasyCrypt](../../formal/easycrypt/README.md)
and in [Lean over VCV-io](../../formal/vcvio/README.md), for classical
adversaries in the game with one key pair and one challenge. Both proofs
reduce to ordinary PRF security of HMAC keyed by the secure half's secret;
neither needs a split-key PRF notion or a random oracle. The EasyCrypt lemmas
hold for any combiner in which the secure half's PRF input includes the other
half's ciphertext, so they cover this combiner and also the cross form in
which each PRF sees only the other half's ciphertext. A combiner in which
each PRF sees only its own half's ciphertext, or none, is broken by a proven
attack. Neither proof uses the index byte or the label, but both models give
the halves independent keys, so they say nothing about related or reused
keys. The proofs are about a model of the combiner and assume the halves'
own security. The paper's own proof has not been compared with them.

The EasyCrypt development also carries the result to `q` challenges under
one key pair ([many challenges](../../formal/easycrypt/README.md#many-challenges)),
at a factor of `q` in the bound. That game hands the adversary all `q`
challenges at once; the adaptive game is not proven. The `_delta` forms of
the multi-challenge lemmas assume both encapsulation distributions are
lossless, which the Go DHKEM's `Encapsulate` is not, since it rejects some
seeds.

## Nesting

`NewHybrid` accepts any two `Scheme` values, including another hybrid, so a
three-way combination such as a curve, ML-KEM and a second lattice scheme can
be built by nesting. Nesting applies the two-way combiner twice. That is not
the same computation as Stainton's three-KEM Algorithm 17, and nobody here
has checked that the security proof covers it. None of the named schemes
nests.

Functional correctness of nesting is proven. In the
[Lean model](../../formal/lean/README.md), `hybridCorrect` shows that the
hybrid of two perfectly correct KEMs is perfectly correct for any combiner,
and its result can be an argument to itself. The lattice schemes are not
perfectly correct, so for them the statement is conditional on each
encapsulation round tripping (`hybrid_roundTrips`).
