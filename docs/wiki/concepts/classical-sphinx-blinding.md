---
title: Classical Sphinx blinding
type: concept
updated: 2026-12-05
sources: [docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md, docs/raw/2026-12-05-eprint-papers.md]
---

# Classical Sphinx blinding

BOLT 4's onion packet is 1,366 bytes whether the route has one hop or twenty.
This page explains the trick that makes that possible and why it does not
survive the move to a KEM.

## The trick

The sender needs a separate shared secret with every hop. The obvious way is
to put one ephemeral public key per hop in the packet. Sphinx avoids that. The
packet carries a single 33-byte secp256k1 point. A hop multiplies it by its
private key to get the Diffie-Hellman secret, then multiplies the same point
by a blinding factor derived from that secret and puts the result in the
packet it forwards. The next hop sees a point that looks unrelated to the one
before, and repeats the step.

The sender can predict every blinded point, because it knows the ephemeral
private key and can compute each hop's blinding factor. It derives all the
secrets up front from one session key. In lightning-onion this is
`generateSharedSecrets` in `sphinx.go`, which keeps a running product of the
session key and the blinding factors (read there on 2026-12-05).

The result is that the key material in the header costs 33 bytes in total,
not 33 bytes per hop.

## What it needs

Blinding works because scalar multiplication commutes: multiplying a point by
the hop's key and then by the blinding factor gives the same result as the
other order. The sender relies on that to compute, without the hop's private
key, the secret the hop will derive from a point the sender never sent in
that form.

## Why a KEM cannot do it

A KEM has three operations: generate a key pair, encapsulate to a public key,
decapsulate a ciphertext. None of them takes a ciphertext for one recipient
and turns it into a ciphertext for another. ML-KEM in particular offers no
commutative operation of the kind above, as the Delving post states. The
post sets isogeny-based schemes aside; they would allow blinding, and
Stainton's paper describes that variant with CSIDH and CTIDH, but notes that
CTIDH implementations perform poorly and that NIKE Sphinx needs two public-key
operations per hop.

So the packet goes back to the obvious layout: one ciphertext per hop. That
is [KEM Sphinx](kem-sphinx.md), and its cost is on the
[packet sizes](packet-sizes.md) page.

## What is lost and what is gained

The loss is size. The gain, noted in Stainton's paper, is that a hop does one
public-key operation instead of two, since there is no point to blind for the
next hop. The paper reports that this roughly doubles unwrap speed for a
classical NIKE. This repo has not benchmarked either format.

A second difference matters for a quantum attacker. In classical Sphinx the
points on successive links are related by a blinding factor, and their
unlinkability rests on a Diffie-Hellman assumption. In KEM Sphinx the
ciphertexts on successive links are independent encapsulations, and the next
one is hidden inside the encrypted routing info until the hop before it
decrypts. That is an argument, not a proof; see
[security properties](security-properties.md).
