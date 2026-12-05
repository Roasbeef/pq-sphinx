---
title: "Source: Post Quantum Lightning, Layer by Layer"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md]
---

# Source: Post Quantum Lightning, Layer by Layer

A Delving Bitcoin post by roasbeef, the owner of this repository, dated
2026-05-05, at
https://delvingbitcoin.org/t/post-quantum-lightning-layer-by-layer/2479. It
surveys every Lightning layer that depends on elliptic-curve cryptography and
sketches a replacement for each. This repository implements its BOLT 4
section.

Only that section is in `docs/raw/`, as the owner pasted it. Statements below
about the rest of the post come from a fetch of the page made on 2026-12-05
and are marked as such. The thread had one post and no replies on that date.

## What the BOLT 4 section says

Today's onion uses Sphinx with a blinding trick, so one key in the packet
serves every hop and the packet stays a fixed size up to 20 hops. ML-KEM has
no commutative operation to blind with (isogenies aside), so the packet must
carry key material per hop. Stainton's paper has "mostly worked everything
out": packet generation and processing are essentially unchanged, except that
each hop gets a KEM ciphertext of about 1 KB instead of sharing a 33-byte
key.

The section assumes, "for now", that one ML-KEM key serves both the BOLT 8
transport and the onion.

It gives two tables. The first is per-hop cost for the three ML-KEM sets
against a 65-byte legacy hop and a roughly 132-byte TLV hop. The second is
total onion size for hop caps of 4, 6, 8, 10, 15 and 20, with 132 bytes per
hop.

It suggests lowering the hop cap, noting a median path of 4 to 6 hops, and
warns that blinded paths and trampoline are squeezed by the larger per-hop
cost.

## What this repo did with each claim

| Claim | Status here |
|---|---|
| Stainton's construction carries over with few changes | Implemented. The adaptations are listed on [KEM Sphinx](../concepts/kem-sphinx.md) |
| Total size table for ML-KEM | Reproduced exactly. `TestPacketSizesMatchPost` asserts all eighteen cells |
| The formula behind the table | Not stated in the post. Fitting gives `N * (C + 132) + 33`, which is what the code's layout produces. See [packet format](../concepts/packet-format.md) |
| Same key for BOLT 8 and the onion | Not adopted or rejected. [Open question](../open-questions.md) |
| Lower the hop cap | Left as a parameter. [Open question](../open-questions.md) |
| Blinded paths and trampoline | Not implemented. [Open question](../open-questions.md) |

## Inconsistencies in the post

The text says per-hop overhead grows "by a factor of 10-20x". The table
directly below gives about 7 times to about 25 times, depending on the ML-KEM
set and on whether the comparison is to a 65-byte or a 132-byte classical
hop. The table is the more precise statement.

The 33-byte constant in the size formula is not explained in the post. In
this repo's layout it is the version byte plus the packet HMAC.

According to the fetch of the full post, its `update_add_htlc` table sizes
the onion with 65-byte hops (for example 16,693 bytes for 20 hops of
ML-KEM-512), while the max-N table above uses 132-byte hops (18,033 bytes for
the same case). The post does not reconcile the two. This repo uses 132. See
[packet sizes](../concepts/packet-sizes.md).

## From the rest of the post

All of this is from the 2026-12-05 fetch, not from the raw excerpt.

The post expects three schemes where secp256k1 served alone: ML-KEM for
transport, ML-DSA for off-chain signatures and SLH-DSA on chain. It argues
for hybrids as a hedge, and says the onion is the one layer that cannot be
hybridized gradually through optional fields. It recommends ML-KEM-768 for
the transport key and says nodes must advertise a KEM key in
`node_announcement`. It says failure messages need no change, since they use
only the per-hop shared secret; that matches
[what this repo implements](../concepts/failure-messages.md). It proposes no
feature bits or TLV types.
