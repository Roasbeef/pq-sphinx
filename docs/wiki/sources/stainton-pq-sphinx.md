---
title: "Source: Stainton, Post Quantum Sphinx"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-eprint-papers.md]
---

# Source: Stainton, Post Quantum Sphinx

David Stainton, "Post Quantum Sphinx", Cryptology ePrint Archive paper
2023/1960, dated 2023-12-31, 19 pages, CC BY. It is the construction this
repository implements. The PDF is not yet in `docs/raw/`; see the stand-in
file there. This summary was written from the copy the owner attached on
2026-12-05, read in full.

## What it says

The paper targets mix networks, and its pseudocode is derived from the
Katzenpost Sphinx specification.

It describes two variants. The first keeps Sphinx's compact header and swaps
the group for a hybrid of a classical and a post-quantum non-interactive key
exchange, such as X25519 with CTIDH, combined by concatenating the two shared
secrets. The paper notes that CTIDH is the only post-quantum NIKE on offer
and that its implementations are slow, made worse by Sphinx needing two
public-key operations per hop.

The second variant is KEM Sphinx, which the rest of the paper specifies. Its
header is a KEM ciphertext, the routing info, and a MAC over both, followed by
a payload. Each hop's routing-info block carries the KEM ciphertext for the
next hop. Section 4 gives fifteen short algorithms for building and
unwrapping a packet. [KEM Sphinx](../concepts/kem-sphinx.md) walks through
them and lists how this repo differs.

Section 5 covers hybrid KEMs: a split-PRF combiner taken from Giacon, Heuer
and Poettering's "KEM Combiners" (ePrint 2018/024), and an "ad hoc hashed
ElGamal" adapter that turns a NIKE into a KEM. See
[hybrid KEMs](../concepts/hybrid-kems.md).

Replay detection uses a hash of the decapsulated shared secret as the tag.

## What it does not say

**There is no security argument.** Section 6, "Security Evaluation", consists
of one sentence: "Proof of equivalence to the classical Sphinx goes here."
Appendix II has headings for a Verifpal proof, a ProVerif proof and a Tamarin
proof, each with nothing beneath it. Section 7, "Implementations", has a
subsection heading for a Go implementation and no text.

So the paper is a specification sketch. Anyone relying on KEM Sphinx being
secure is relying on its resemblance to Sphinx, not on a published proof.
This is the main reason for the repo's [formal plan](../../formal/plan.md).

The paper fixes no primitives. KDF, MAC, stream cipher and wide-block cipher
are abstract.

Its abstract claims KEM Sphinx "doubles processing speed", and section 4.4
says unwrapping is "roughly twice as fast" as NIKE Sphinx, because one of two
public-key operations is removed. The only timing figure in the paper is
160,233 nanoseconds for the two X25519 operations of NIKE Sphinx on the
author's laptop. There is no benchmark table.

## Errors and oddities in the pseudocode

These do not affect this repo, which follows BOLT 4's mechanics for the same
steps, but a reader implementing from the paper should know.

Algorithm 18's encapsulation computes a value named `ss3` and returns `ss2`,
which is never defined, and its decapsulation assigns `s` and then reads
`ss`. Algorithm 4
ends by returning `payload`, which that algorithm never touches. Algorithm 9
is missing a closing parenthesis. Several variable names are misspelled.

## How this repo uses it

The two header changes are adopted as specified. The payload section and its
SPRP are dropped, since BOLT 4 has no separate payload. The MAC covers the
version byte and the associated data as well as the paper's alpha and beta.
The combiner is the general split-key PRF form from the Giacon, Heuer and
Poettering paper, with each PRF taking both ciphertexts. It is not a
byte-for-byte copy of the paper's Algorithm 16. The hashed
ElGamal adapter is implemented with both public keys in a fixed order on both
sides. Details are on the concept pages linked above.
