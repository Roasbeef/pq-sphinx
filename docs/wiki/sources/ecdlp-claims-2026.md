---
title: "Source: the 2026 claims of faster elliptic-curve discrete logs"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-ecdlp-claims-search.md, docs/raw/2026-12-05-owner-direction.md]
---

# Source: the 2026 claims of faster elliptic-curve discrete logs

The owner's reason for the secp384k1 hybrids was a speedup in finding
elliptic-curve discrete logs, described as "N/3" and later as something one
finds rumors about ([owner direction](owner-direction.md)). The source is a
blog post of 2026-12-05 that reports exactly that rumor. A search the same
day also found three unrefereed papers claiming faster classical
algorithms, which may or may not be related.
[The raw note](../../raw/2026-12-05-ecdlp-claims-search.md) has the details
and the links. The papers themselves were not read, only two secondary
pages about them.

## The rumor

John D. Cook, "Cryptography rumors are getting more specific"
(<https://www.johndcook.com/blog/2026/12/05/dlp-attack/>), reports
speculation that a new algorithm lowers the security of an N-bit curve from
N/2 bits to N/3 bits, with RSA unaffected. The post names no paper, no
algorithm and no author of the result, and calls it rumor throughout.

Its arithmetic is the argument for this repository's larger curve. At N/3,
a 256-bit curve gives about 85 bits, which the post prices at tens of
millions to a billion dollars of energy: expensive, but within reach of a
well-funded attacker and far from the 128 bits the curve was chosen for. A
384-bit curve gives 128 bits again.

## The papers the search found

Between late October and late November 2026, three works claimed classical
algorithms for the elliptic-curve discrete logarithm that are
asymptotically faster than Pollard's rho: one from Bochum and MPI-SP, one
by Kaarelson, and one from Zhejiang University (IACR ePrint 2026/3020). The
claimed running times are subexponential in the bit length, of the form
`2^O(b / (log b)^(1/4))` or `2^O(b / sqrt(log log b))`, or `p^(2/m + o(1))`
for a parameter `m`.

All three depend on unrefereed October 2026 results about the Exponential
Time Hypothesis, which were still under examination when the pages were
written.

## What it does to real curves

Nothing, by every estimate the pages report. Where a crossover against
Pollard's rho is given, it sits at primes of tens of thousands of digits or
more. The authors of two of the works say so themselves, and Steven
Galbraith wrote that the method has no impact on real-world systems. For
secp256k1, rho at about `2^128` group operations is still the best known
classical attack.

## What it means for the secp384k1 hybrids

The rumor and the papers do not obviously describe the same thing. The
papers' running times have the exponent `b` divided by a very slowly
growing function, with constants that put any advantage far beyond
practical sizes. An attack costing `2^(n/3)` would be a different and much
more practical result. Nothing read here links the two, and no public
algorithm with that cost was found. The rest of this section is this wiki's
reasoning, not a source's.

If the rumor is true, a hybrid over secp256k1 has a classical half worth
about 85 bits, and one over secp384k1 has 128. A classical half exists in a
hybrid to cover a break of the lattice half, so its margin against
classical attack is the whole of what it contributes. The larger curve
costs 15 bytes per hop over secp256k1 (see
[packet sizes](../concepts/packet-sizes.md)), which is why the secp384k1
hybrids are in the scheme list.

If the rumor is false, the cost is those 15 bytes and a dependency on a
curve implementation with no outside review. That second cost is the real
one; see [the secp384k1 repository](secp384k1-repo.md).

The rumor is about generic prime-order curves, so it would apply to
secp384k1 as it does to P-384. Whether an attack of that kind exploits
structure that some curves have and others lack is unknown, since the
algorithm is unknown.

Against a quantum attacker the curve size changes little. The same search
returned 2026 resource estimates for Shor's algorithm on secp256k1 of
around 1,200 to 1,450 logical qubits. See [DHKEM](../schemes/dhkem.md) and
[hybrids](../schemes/hybrids.md).
