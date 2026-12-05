# Search for the "N/3 ecdlog speedup" (2026-12-05)

The owner asked for a search for the claim behind the secp384k1 hybrids,
describing it as something one finds "sort of rumors about". This file
records what the search returned. None of the papers was opened; everything
below is from two secondary pages and from search-result summaries.

## Pages read

- Marin Ivezic, "Subexponential ECDLP Claims: No P-256 Break Shown",
  postquantum.com, published 2026-11-26, modified 2026-12-05.
  <https://postquantum.com/security-pqc/subexponential-ecdlp-attacks/>
- Symbolic Software, "The Post-Quantum Transition Is Now an Operational
  Priority", 2026-12-02.
  <https://symbolic.software/blog/2026-12-02-post-quantum-transition/>

Two posts on X by Charles Guillemet appeared in the results
(<https://x.com/P3b7_/status/2116208032539451532>,
<https://x.com/P3b7_/status/2126363296143942122>) and could not be fetched.

## What those pages report

Three works from October and November 2026 claim classical algorithms for
the elliptic-curve discrete logarithm that are asymptotically faster than
Pollard's rho. As the pages give them:

| Work | Where | Claimed running time on a `b`-bit prime field |
|---|---|---|
| Akshima, Bacho, Huang, Kiltz, Nishaburi, Nooripoor, Tittelbach, Wiedijk (Bochum, MPI-SP), "A Subexponential Time Algorithm for Elliptic Curve Discrete Logarithm" | GitHub `bochum-crypto/subexponential-ecdl`, first posted 2026-10-28 | Expected `2^O(b / (log b)^(1/4))`, randomized. The paper calls the result "asymptotic and conditional". |
| Kaarelson | GitHub `kaarelkaarelson/fast-ecdlp`, version 2 dated 2026-11-01 | Las Vegas, expected `p^(2/m + o(1))` for each fixed `m`. |
| Liu, Zhang, Ren (Zhejiang), "A Deterministic Subexponential-time Algorithm for the Discrete Logarithm Problem" | IACR ePrint 2026/3020, received 2026-11-24 | Worst case `2^O(b / sqrt(log log b))`, deterministic, for prime-order curves. No constants given. |

All three rest on unrefereed results about the Exponential Time Hypothesis
published in October 2026. The Zhejiang paper calls one such construction
its "sole unrefereed premise". The researchers examining that result had
posted no findings as of 2026-12-03, per the first page.

On practical effect the pages agree. Every explicit estimate puts the
point where one of these beats Pollard's rho at primes of tens of thousands
of digits or more: about 39,000 digits for the Bochum work after a
correction by Alfred Menezes, about 19 million for Kaarelson's second
version. The Zhejiang paper gives no estimate. Steven Galbraith wrote on
2026-10-29 that the method "has no impact on real-world systems".

Neither page states an exponent of `1/3` or `n/3` for any of these.
Kaarelson's exponent is `2/m`. Neither page says anything about 384-bit
curves, or that a larger curve buys margin against these algorithms.

## Quantum results in the same search

These are a different subject but turned up alongside, and are the other
thing "ecdlog speedup" might refer to.

- Google, arXiv 2603.28846 (March 2026): Shor's algorithm on secp256k1 with
  fewer than 1,200 logical qubits and 90 million Toffoli gates, or fewer
  than 1,450 and 70 million.
- IonQ, IACR ePrint 2026/1916: secp256k1 in about 25.7 days on a trapped-ion
  machine with 19,397 physical qubits, 63% success probability.

## The source the owner then supplied

After the search, the owner gave the page the remark came from:

- John D. Cook, "Cryptography rumors are getting more specific",
  2026-12-05. <https://www.johndcook.com/blog/2026/12/05/dlp-attack/>

Summarized, not copied. The post reports speculation, which it calls
rumor, that a new algorithm reduces the security of an N-bit elliptic curve
key "from N/2 bits to N/3 bits", with nothing changed for RSA. It names no
paper and no algorithm. It works out the consequences: a 256-bit curve
would give about 85 bits, which the author prices by energy at somewhere
between 10 million and 1 billion US dollars, and a 384-bit curve would give
128 bits, the level 256-bit curves were thought to have. It cites a post by
Justin Drake advising that holders of under 10 million dollars need take no
action, and mentions speculation that the NSA's long-standing P-384
recommendation reflects earlier knowledge of such an attack.

The post does not connect the rumor to the three works above, and nothing
read here says they are the same thing. Their stated running times are not
of the form `2^(n/3)`.
