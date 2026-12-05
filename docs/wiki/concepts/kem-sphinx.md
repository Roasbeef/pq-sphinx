---
title: KEM Sphinx
type: concept
updated: 2026-12-05
sources: [docs/raw/2026-12-05-eprint-papers.md, packet.go, process.go, failure.go]
---

# KEM Sphinx

KEM Sphinx is Sphinx with the blinded group element replaced by one KEM
ciphertext per hop. David Stainton introduced it in "Post Quantum Sphinx"
([source page](../sources/stainton-pq-sphinx.md)). This page describes his
construction and then how this repository adapts it to Lightning.

## Stainton's construction

The paper changes two things in the Sphinx header. The first field, which was
a public key, becomes a KEM ciphertext encrypted to the next hop. And each
hop's block of routing information now contains the KEM ciphertext for the
hop after it.

A packet has four parts, which the paper names with the Sphinx letters: the
KEM ciphertext (alpha), the routing info (beta), a MAC over alpha and beta
(gamma), and a payload ciphertext (delta). To build one, the sender
encapsulates to every hop's public key, runs each shared secret through a KDF
to get three keys (header MAC, header encryption, payload encryption), and
wraps the routing info from the last hop outward. The payload is encrypted
once per hop with a wide-block cipher (an SPRP).

To unwrap, a hop decapsulates alpha, derives its keys, checks the MAC,
decrypts the routing info with a stream cipher after appending zero padding,
reads its routing commands, and takes the next alpha, beta and gamma from the
decrypted block. It decrypts one layer of the payload. The replay tag is a
hash of the shared secret.

The paper leaves the primitives abstract and fixes the per-hop routing info
at a constant length.

## The adaptation in this repository

The code keeps Stainton's two header changes and otherwise follows BOLT 4 as
deployed, so that as little as possible of the existing protocol has to move.
All of the following is read from `packet.go` and `process.go`.

| Aspect | Stainton's paper | This repository |
|---|---|---|
| Payload section (delta) | Present, SPRP-encrypted per hop | Absent. A hop's data lives in its frame, as in BOLT 4 |
| Per-hop routing info | Fixed length | Variable: a BigSize length, then the payload |
| End of route | Absence of a next-hop command | A zero HMAC in the frame, as in BOLT 4 |
| Next hop's ciphertext | In every hop's block | In every frame except the final hop's, which omits it |
| MAC input | alpha and beta | The version byte, alpha, beta, and associated data that is never sent |
| KDF | One KDF, three keys | BOLT 4's labelled HMAC-SHA256 (see [key schedule](key-schedule.md)) |
| Stream cipher | Abstract | ChaCha20 with a zero nonce |
| Padding of unused space | Random bytes from an RNG | Random bytes from the sender's reader |
| Replay tag | Hash of the shared secret | HMAC-SHA256 with the label "replay" |

Dropping the final frame's ciphertext saves one ciphertext per packet. It is
why an N-hop packet costs N ciphertexts and not N+1: one in the header and
N-1 inside the routing info. The [packet format](packet-format.md) page has
the layout.

The frame order differs from what a reader of the paper might expect. The
next hop's HMAC comes before the next hop's ciphertext, because the HMAC
decides whether a ciphertext follows at all.

## What a hop does

`Process` in `process.go` runs these steps in this order:

1. Validate the parameters (`ErrParams` if they are unusable), then check
   the version byte and the two field lengths.
2. Decapsulate the header ciphertext to get the shared secret. An invalid
   ciphertext, `kem.ErrCiphertext`, is reported as `ErrHMAC`. Any other
   error from the scheme, such as `kem.ErrKeyType` for a private key of the
   wrong scheme, is the caller's mistake and is returned as it is.
3. Recompute the HMAC over the version byte, ciphertext, routing info and
   associated data, and compare with `hmac.Equal`. Any mismatch is
   `ErrHMAC`.
4. Decrypt the routing info with the "rho" keystream.
5. Read the BigSize length, the payload and the 32-byte next HMAC.
6. If the next HMAC is all zero, stop: this hop is the destination.
7. Otherwise read the next ciphertext, drop the frame from the front of the
   routing info, and extend the tail with more keystream to keep the length
   constant.

Nothing from the packet is parsed before the HMAC check passes. Step 7 is
where the [filler](filler.md) comes from.

## The failure path

Failure messages travel back using only the per-hop shared secrets, so
BOLT 4's base scheme applies unchanged, and the code reproduces BOLT 4's
failure test vector. See [failure messages](failure-messages.md) for that
and for the two parts of BOLT 4's failure handling that are not implemented.
