---
title: "Source: the onion-routing security model (Sphinx, and its corrections)"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-onion-security-model-papers.md, docs/formal/plan.md]
---

# Source: the onion-routing security model

Three papers define what it means for an onion packet format to be secure,
and any proof about this repository's format has to be stated against them.
[The raw note](../../raw/2026-12-05-onion-security-model-papers.md) records
how much of each was read. The working copy of the model, with the mapping
to this format and the requirements it puts on the ProVerif and Tamarin
models, is the "security model" section of the
[formal plan](../../formal/plan.md). This page is the short version.

## Sphinx (Danezis and Goldberg, 2009)

Sphinx proves the four properties of Camenisch and Lysyanskaya's 2005
framework: correctness, integrity, wrap resistance and security. That
framework shows the four together realize an ideal onion-routing
functionality in the Universal Composability model.

The adversary sees all traffic, injects and modifies messages, and controls
every node on a path but one. Timing, dropping, flooding and n-1 attacks are
out of scope. The assumptions are decisional Diffie-Hellman in the group,
random oracles for the key-derivation hashes, a PRF MAC, a PRG stream and a
wide-block pseudo-random permutation for the payload.

Integrity in this framework is not "packets cannot be forged". It is a bound
on path length: nobody, even with every private key, can build a message
that more than `r + 1` honest nodes in a row accept. Wrap resistance says
nobody can build a message that processes into a given one. Security is a
distinguishing game around one honest node: the adversary picks two paths
that agree up to that node, gets a message built for one of them, may ask
the node to process anything whose header differs from the challenge, and
must say which path was used. The proof replaces the node's shared secret by
a random one (Diffie-Hellman), then the rest of the message by random
strings (PRG, MAC, permutation).

## The corrections (Kuhn, Beck and Strufe, 2020)

The four properties do not imply the ideal functionality, and Sphinx itself
leaks: the last node sees where the sender's zero padding ends, which bounds
the path length. The game stops at the honest node and so says nothing about
a corrupt receiver. Restricting the oracle to changed headers hides tagging
of the payload. Integrity and wrap resistance contribute nothing to privacy.

The replacement is three properties: onion correctness, layer unlinkability
(an adversary cannot connect what enters an honest node to what leaves it)
and tail indistinguishability (nodes after an honest node learn nothing
about the path before it). A Sphinx variant with random padding and per-hop
authenticated encryption of the payload meets them, for forward messages
only. Replies need a different framework (Kuhn, Hofheinz, Rupp and Strufe,
2021), which was read here only as an abstract.

## What it means for this repository

Each of these is argued in the formal plan and none is proven.

The format already has the two repairs. Its unused routing block is random
(see [the filler](../concepts/filler.md)), and it has no payload outside the
authenticated block, so there is nothing to tag
(see [packet format](../concepts/packet-format.md)).

The Diffie-Hellman step of the Sphinx proof becomes an IND-CCA2 step. A MAC
step is still needed for oracle queries that reuse the challenge ciphertext. That is the reason
for the IND-CCA2 requirement on [the KEM interface](../concepts/kem-interface.md).

Wrap resistance no longer comes from blinding, since there is none
(see [classical Sphinx blinding](../concepts/classical-sphinx-blinding.md)).
It would have to come from the keystream tail of a forwarded packet, and it
holds only against someone who lacks the producing hop's secret, because a
hop's payload is consumed and not forwarded.

The path-length bound is not `max_hops`, because small payloads let more
hops fit.

Lightning binds the same `payment_hash` into every hop's HMAC, so colluding
hops link a payment without touching the packet. A proof of layer
unlinkability is a statement about the packet format and not about payment
privacy. See [security properties](../concepts/security-properties.md).
