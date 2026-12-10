---
title: KEM Sphinx
type: concept
updated: 2026-12-09
sources: [docs/raw/2026-12-05-eprint-papers.md, docs/spec/pq-onion-routing.md, packet.go, process.go, failure.go, kem/hybrid.go]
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

## Construction and processing as diagrams

These two diagrams follow "Packet construction" and "Onion decryption" in
[the spec](../../spec/pq-onion-routing.md), with the KEM step drawn for a
[hybrid](hybrid-kems.md). For a suite with one KEM, each KEM box is a single
`Encaps` or `Decaps` and `ss` is its output. `label` is
`"pq-sphinx/hybrid/" || name1 || "+" || name2`. The diagrams in
[architecture](../../architecture.md) show the same two paths at the level
of the Go functions; unlike those, the second diagram here includes the
replay check, which the spec requires of a hop. `Process` does not do it:
its callers use `Router` or check the tag it returns.

The origin node builds a packet:

```mermaid
flowchart TD
    A["Route: pk[0..n-1], payload[0..n-1], associated data ad"] --> B

    subgraph KEM["Per hop i: hybrid encapsulation"]
        B["Encaps to pk[i] with fresh randomness"] --> B1["DHKEM half: ct1 = ephemeral point, ss1"]
        B --> B2["Lattice half: ct2 = ML-KEM ciphertext, ss2"]
        B1 --> C["ct[i] = ct1 || ct2"]
        B2 --> C
        C --> D["ss[i] = HMAC(ss1, label || 0x01 || ct[i]) XOR HMAC(ss2, label || 0x02 || ct[i])"]
    end

    D --> E["rho[i] = HMAC('rho', ss[i])<br/>mu[i] = HMAC('mu', ss[i])"]
    E --> F["Compute filler from the rho[0..n-2] streams"]
    F --> G["routing_info = R random bytes<br/>next_hmac = 32 zero bytes"]
    G --> H

    subgraph WRAP["For i = n-1 down to 0"]
        H["Build frame i: length || payload[i] || next_hmac || ct[i+1]<br/>(the last frame has no ciphertext)"] --> I["Shift routing_info right by the frame length, write the frame at the front"]
        I --> J["XOR routing_info with the ChaCha20 stream for rho[i]"]
        J --> K["If i = n-1: overwrite the tail with the filler"]
        K --> L["next_hmac = HMAC(mu[i], version || ct[i] || routing_info || ad)"]
        L -->|"next i"| H
    end

    L --> M["Packet = version || ct[0] || routing_info || next_hmac"]
```

Each hop processes it:

```mermaid
flowchart TD
    A["Receive: version || kem_ciphertext || routing_info || hmac"] --> B{"Length is 1 + C + R + 32<br/>and version is known?"}
    B -->|no| X["Reject"]
    B -->|yes| C

    subgraph KEM["Hybrid decapsulation with the hop's key"]
        C["Split kem_ciphertext into ct1 || ct2"] --> C1["DHKEM half: ss1"]
        C --> C2["Lattice half: ss2"]
        C1 --> D["ss = HMAC(ss1, label || 0x01 || ct) XOR HMAC(ss2, label || 0x02 || ct)"]
        C2 --> D
    end

    D --> E["mu = HMAC('mu', ss)<br/>rho = HMAC('rho', ss)"]
    E --> F{"HMAC(mu, version || kem_ciphertext || routing_info || ad)<br/>equals hmac, and Decaps succeeded?"}
    F -->|no| X
    F -->|yes| G["XOR routing_info with the ChaCha20 stream for rho"]
    G --> H{"Frame at the front parses<br/>and fits in R bytes?"}
    H -->|no| X
    H -->|yes| I{"Replay tag already seen?"}
    I -->|yes| X
    I -->|no| J["Record the replay tag"]
    J --> K{"next_hmac all zero?"}
    K -->|yes| L["Final node: deliver the payload"]
    K -->|no| M["Forward: version || next_kem_ciphertext ||<br/>remaining routing_info extended with rho stream bytes || next_hmac"]
```

## The failure path

Failure messages travel back using only the per-hop shared secrets, so
BOLT 4's base scheme applies unchanged, and the code reproduces BOLT 4's
failure test vector. See [failure messages](failure-messages.md) for that
and for the two parts of BOLT 4's failure handling that are not implemented.
