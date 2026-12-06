---
title: Open questions
type: questions
updated: 2026-12-05
sources: [docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md, docs/raw/2026-12-05-owner-direction.md, docs/raw/2026-12-05-eprint-papers.md, params.go, kem/sizes.go, kem/lattice.go, docs/raw/2026-12-05-kaiburr-reference-code.md]
---

# Open questions

What has not been decided, built or verified. For what has, start at the
[overview](overview.md). Each entry says where the
question comes from. When one is settled, move the answer to the page it
belongs on, record the decision under [adr/](../adr/README.md) if it has
lasting consequences, and delete the entry here.

## Protocol decisions

**The hop cap and the mandatory suite.** The Delving post suggests lowering
the 20-hop maximum, since the median path is 4 to 6 hops, but does not pick a
number. The code takes the cap as a parameter (`NewParams` in `params.go`).
The choice interacts with the KEM: the [size tables](concepts/packet-sizes.md)
show ML-KEM-768 at 20 hops costs 24,433 bytes, while Kaiburr-4608 cannot go
past 8 hops in one Lightning message. Which suite the specification makes
mandatory is undecided.

**One KEM key or two.** The Delving post assumes "the same ML-KEM key is used
for BOLT 8 encrypted transport creation, and also the onion layer". That is an
assumption, not a ruling. Reusing one key across two protocols needs an
argument that neither protocol acts as a decapsulation oracle for the other.

**Mixed-suite routes.** `Params` fixes one KEM for the whole packet, so every
hop on a route must use the same scheme. A route across nodes that advertise
different schemes would need each frame to say how long the next ciphertext
is. Nothing in the code or the spec draft supports that today.

**Blinded paths, trampoline and onion messages.** The post notes that the
larger per-hop cost eats into the outer onion for blinded paths and
trampoline, and gives no numbers. Route blinding in BOLT 4 itself relies on
the same secp256k1 blinding that this format removes, so it needs its own
post-quantum design. Onion messages use a larger routing-info size in
lightning-onion (32,768 bytes, see
[the BOLT 4 source page](sources/bolt4-lightning-onion.md)). None of the
three is implemented or specified here.

**Blinding for the classical half of a hybrid.** A hybrid ciphertext carries
one curve point per hop (33 or 48 bytes). In principle the classical half
could keep using Sphinx blinding, with a single point in the header, and save
those bytes on every later hop. Nobody has worked out whether the split-key
combiner's proof survives that, and the saving is under 5% of a hybrid
ML-KEM-768 hop. Unexamined.

## Claims that need a source

**The "N/3 speedup" for elliptic-curve discrete logs.** The owner's reason
for pairing the lattice KEM with [secp384k1](sources/secp384k1-repo.md) rather
than secp256k1 was stated on 2026-12-05 as: "if ther's now an N/3 speed up in
finding ecdlog, this gives us additioanl room and can keep the hybrid ream
alive" ([owner direction](sources/owner-direction.md)). No paper or result was
named at the time. The source is a blog post of 2026-12-05 reporting a rumor
that a new algorithm takes an N-bit curve from N/2 bits of security to N/3,
which would leave a 256-bit curve at about 85 bits and a 384-bit curve at
128 ([the 2026 claims](sources/ecdlp-claims-2026.md)). It is a rumor: no
paper or algorithm is named. A search the same day found three unrefereed
papers claiming faster classical algorithms, none with that cost and none
affecting curves of practical size. What is still open is whether the
rumored result exists, and if it does, whether it applies to every
prime-order curve. Until then the secp384k1 hybrids are a hedge against a
rumor, priced at 15 bytes per hop. Note that a hybrid's classical half only
defends against a classical attacker: the secp384k1 repository's own README
says the curve falls to Shor's algorithm like every other.

**Stainton's security argument.** Section 6 of the paper is a one-line
placeholder and the three proof headings in its appendix are empty (see
[the source page](sources/stainton-pq-sphinx.md)). There is no published proof
of KEM Sphinx to cite. The [formal plan](../formal/plan.md) is this repo's
answer.

## Things not built

**Kaiburr hybrids and Kaiburr's remaining checks.** [Kaiburr](schemes/kaiburr.md)
is implemented in Go and matches the authors' reference program for the first
100 of its 10,000 iterations. The three Kaiburr hybrids are sized but not
built, since they are not in `kem.All()`. The lattice code has had no
constant-time audit and no benchmark, and the comparison with the reference
code has not been run past 100 iterations.

**Replay-log pruning.** `MemoryReplayLog` never forgets a tag. A node needs a
persistent log and a rule for dropping entries, for instance by HTLC expiry as
lightning-onion's log does. See
[replay protection](concepts/replay-protection.md).

**Constant-time behavior.** Nothing here has been measured for timing leaks.
Neither Diffie-Hellman KEM is constant time. The secp384k1 variable-base
multiplication is documented as variable time, and the secp256k1 scheme
calls a library ECDH routine that makes no constant-time claim (see
[DHKEM](schemes/dhkem.md)).

**The rest of BOLT 4's failure handling.** `DecryptError` strips one layer
per route hop, where BOLT 4 recommends a fixed 27 iterations so that timing
does not reveal the route length. `attribution_data` is not implemented
either. See [failure messages](concepts/failure-messages.md).

## Raw sources not yet on disk

The two ePrint PDFs and the LLM wiki gist could not be saved into `docs/raw/`
on 2026-12-05. Stand-in files there say where to get them and what to name
them. See [the log](../log.md).
