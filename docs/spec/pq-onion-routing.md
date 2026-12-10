# Onion Routing Protocol with KEM Sphinx

Status: draft 0, 2026-12-05. Intended to replace the packet construction,
decryption and filler sections of BOLT #4. Nothing here is deployed, the
suite and version assignments are open, and no security proof exists yet
(see [Security considerations](#security-considerations)).

The reference implementation is the Go module at the root of this
repository. Where this text and the code disagree, that is a bug in one of
them; the test vectors in `testdata/vectors.json` are the tie-breaker.

## Overview

BOLT #4 builds its onion packets with Sphinx. The sender puts one secp256k1
ephemeral public key in the packet, and each hop blinds that key before
forwarding it, so every hop derives its own shared secret from what looks to
it like a fresh key. The packet stays 1366 bytes however long the route is.

That design rests entirely on elliptic curve Diffie-Hellman, which Shor's
algorithm breaks. An attacker who records onion packets today and later
obtains a quantum computer recovers every hop's shared secret, and with them
the full route and every payload.

The replacement for ECDH that NIST has standardized, ML-KEM, is a key
encapsulation mechanism (KEM). A KEM has no operation that turns a
ciphertext for one key into a ciphertext for another, so blinding has no
equivalent. This document therefore follows the KEM Sphinx construction of
Stainton [1]: the sender encapsulates to every hop separately, the packet
header carries the ciphertext for the first hop, and each hop's routing
frame carries the ciphertext for the hop after it.

Everything else is kept from BOLT #4 on purpose: the layered ChaCha20
encryption of a fixed-size routing block, the HMAC chain, the filler, the
BigSize-prefixed TLV payloads, the zero HMAC that marks the final hop, and
the failure-message scheme. A reader who knows BOLT #4 needs to learn only
where the ciphertexts go.

The cost is size. A hop that costs 65 to 132 bytes today costs that plus one
KEM ciphertext: 1,088 bytes for ML-KEM-768. [Packet sizes](#packet-sizes)
has the tables.

## Table of contents

- [Conventions](#conventions)
- [KEM requirements](#kem-requirements)
- [Suites](#suites)
- [Key generation](#key-generation)
- [Pseudo-random byte stream](#pseudo-random-byte-stream)
- [Packet structure](#packet-structure)
- [Packet construction](#packet-construction)
- [Filler generation](#filler-generation)
- [Onion decryption](#onion-decryption)
- [Replay protection](#replay-protection)
- [Returning errors](#returning-errors)
- [Composite KEMs](#composite-kems)
- [Packet sizes](#packet-sizes)
- [Security considerations](#security-considerations)
- [Not yet specified](#not-yet-specified)
- [Differences from BOLT #4](#differences-from-bolt-4)
- [Test vectors](#test-vectors)
- [References](#references)

## Conventions

The key words MUST, MUST NOT, SHOULD, SHOULD NOT and MAY are to be read as in
RFC 2119.

- `||` is concatenation of byte strings.
- HMAC is HMAC-SHA256 [RFC 2104]. Hashes are SHA-256 unless stated.
- `BigSize` is the variable-length integer of BOLT #1. Encodings MUST be
  minimal.
- The *origin node* builds the packet. A *hop* is a node that processes it.
  The *final node* is the last hop.
- `C` is the ciphertext length of the suite's KEM and `R` is the suite's
  `routing_info` length, both in bytes.
- `ad` is the *associated data*: bytes that the origin node and every hop
  already agree on, and that are bound into the packet without being sent.
  For an HTLC it is the 32-byte `payment_hash`, as in BOLT #4.

## KEM requirements

A suite's KEM is three algorithms.

- `KeyGen() -> (pk, sk)`
- `Encaps(pk) -> (ct, ss)`
- `Decaps(sk, ct) -> ss`

A KEM used with this protocol:

- MUST be IND-CCA2 secure. Hops decapsulate ciphertexts chosen by anyone who
  can send them a packet, and the HMAC check reveals whether the result was
  the expected secret.
- MUST produce a shared secret `ss` of exactly 32 bytes.
- MUST have fixed-length public keys and ciphertexts.
- MUST bind the ciphertext into the shared secret: two distinct ciphertexts
  MUST NOT decapsulate to the same secret under one key, except with
  negligible probability. The replay tag is derived from the secret alone,
  so a ciphertext that could be altered without changing the secret would
  need the packet HMAC to catch it. The HMAC does cover the ciphertext, as
  a second check.
- MUST be used with a key pair that serves one suite only. A node that
  supports two suites generates two key pairs.

`Decaps` MAY fail explicitly (for example, on a ciphertext that is not a
valid curve point) or implicitly, by returning a pseudo-random secret
unrelated to any honest one. A hop MUST report both the same way; see
[Onion decryption](#onion-decryption).

The reference implementation fixes these requirements as the Go interface
`kem.Scheme`. Any scheme that satisfies it can be dropped in. Kaiburr [3],
which keeps ML-KEM's three-algorithm interface and changes only the sizes,
was added that way, with no change to the interface or to the packet code.

## Suites

A *suite* fixes the three parameters that all nodes on a route must share:

| Parameter | Meaning |
|---|---|
| `version` | The first byte of the packet. |
| KEM | The scheme hops are addressed with, which fixes `C`. |
| `max_hops` | The longest route, which fixes `R`. |

`R` is derived from `max_hops` with a budget of 132 bytes per hop for the
hop's length prefix, payload and HMAC:

    R = max_hops * 132 + (max_hops - 1) * C

Every hop except the final one also carries a ciphertext, which is where the
second term comes from. The 132 is a budget for sizing the packet, not a
limit on any one hop: a route MAY use fewer hops with larger payloads, as
long as the frames fit in `R`.

All packets of a suite have the same length, `1 + C + R + 32` bytes.

**Open.** No suite is assigned yet. The reference implementation takes the
version, the KEM and `R` as independent parameters and its test vectors use
version 1 as a placeholder. The decisions to make are which KEM is mandatory
and what `max_hops` is; [Packet sizes](#packet-sizes) lays out the
candidates. A packet is built for exactly one suite. Routes that mix KEMs
from hop to hop are not supported, because a hop could not know the length
of the ciphertext it must forward without further signalling.

Each node advertises one KEM public key per suite it supports. How it does
so (a `node_announcement` TLV, and whether the key is shared with the BOLT
#8 handshake) is outside this document.

## Key generation

Keys are derived from a hop's shared secret `ss` exactly as in BOLT #4:

    key = HMAC(key = key_type, message = ss)

where `key_type` is one of these ASCII strings, without a terminator.

| `key_type` | Use |
|---|---|
| `rho` | ChaCha20 key for the `routing_info` stream. |
| `mu` | HMAC key for the packet. |
| `um` | HMAC key for a failure message. |
| `ammag` | ChaCha20 key for a failure message. |
| `replay` | The replay tag (see [Replay protection](#replay-protection)). |

BOLT #4's `pad` key type is not used. BOLT #4 derives it from the session
key to produce the initial padding of the routing block; this protocol has
no session key, and the origin node draws that padding from its random
number generator instead.

## Pseudo-random byte stream

The byte stream for a key is the ChaCha20 [RFC 8439] keystream under that
key with a 96-bit all-zero nonce and an initial block counter of zero. Each
key is used for one stream only, so the fixed nonce is safe.

## Packet structure

    onion_packet:
      [1 : version]
      [C : kem_ciphertext]
      [R : routing_info]
      [32: hmac]

`kem_ciphertext` is addressed to the hop that receives the packet.
`routing_info` is a sequence of *frames*, one per hop from that hop onward,
followed by filler; all of it is encrypted under one stream per hop already
traversed. `hmac` authenticates the packet to the receiving hop.

A frame, once decrypted, is:

    frame:
      [BigSize : length]
      [length  : payload]
      [32      : next_hmac]
      [C       : next_kem_ciphertext]   (absent when next_hmac is all zero)

`payload` is the hop's TLV stream, with the contents BOLT #4 defines for
`payload`. `next_hmac` and `next_kem_ciphertext` are the `hmac` and
`kem_ciphertext` of the packet the hop forwards. An all-zero `next_hmac`
tells the hop it is the final node, and its frame ends there.

Unlike Stainton's format [1], there is no separate payload section encrypted
under a wide-block cipher. Lightning delivers data to each hop, not only to
the final one, and BOLT #4 already carries it in the routing block.

## Packet construction

The origin node has a route of `n` hops with KEM public keys `pk[0..n-1]`
and payloads `payload[0..n-1]`, and the associated data `ad`.

1. Compute each frame's length: `len(BigSize(len(payload[i]))) +
   len(payload[i]) + 32`, plus `C` for every hop but the last. The origin
   node MUST NOT build a packet whose frame lengths sum to more than `R`.
   This layer allows a zero-length payload; whether one is meaningful is
   up to the payload's own rules.
2. For each hop, compute `(ct[i], ss[i]) = Encaps(pk[i])` with fresh
   randomness. Derive `rho[i]` and `mu[i]` from `ss[i]`.
3. Compute the filler as described in [Filler
   generation](#filler-generation).
4. Initialize `routing_info` to `R` bytes from a cryptographically secure
   random number generator. It MUST NOT be initialized to a constant: the
   final node sees whatever part of it the route does not use.
5. Set `next_hmac` to 32 zero bytes. For `i` from `n-1` down to `0`:
   1. Build frame `i` from `payload[i]`, `next_hmac` and, unless `i = n-1`,
      `ct[i+1]`.
   2. Shift `routing_info` right by the frame's length, discarding the bytes
      that fall off the end, and write the frame at the front.
   3. XOR `routing_info` with the first `R` bytes of the stream for
      `rho[i]`.
   4. If `i = n-1`, overwrite the tail of `routing_info` with the filler.
   5. Set `next_hmac = HMAC(mu[i], version || ct[i] || routing_info ||
      ad)`.
6. The packet is `version || ct[0] || routing_info || next_hmac`.

The origin node keeps `ss[0..n-1]` until the HTLC resolves, to decrypt a
failure message, and MUST NOT reuse any encapsulation randomness.

## Filler generation

Each hop removes its frame from the front of `routing_info` and, to keep the
length at `R`, extends the tail with bytes of its own stream. By the time
the packet reaches the final node, the tail consists of bytes the origin
node never wrote but can predict. The final node's HMAC has to cover them,
so the origin node computes them first.

Let `s[i]` be the length of frame `i`. Start with an empty `filler`. For `i`
from `0` to `n-2`:

1. Let `offset = R - len(filler)`.
2. Append `s[i]` zero bytes to `filler`.
3. XOR `filler` with bytes `offset` through `R + s[i] - 1` of the stream for
   `rho[i]`.

The result has length `s[0] + ... + s[n-2]`. For a single-hop route it is
empty.

This is BOLT #4's filler with one generalization: frames differ in length
not only through their payloads but also because the final frame has no
ciphertext.

## Onion decryption

A hop that receives a packet:

1. MUST reject the packet if its length is not `1 + C + R + 32` or its
   `version` is not one the hop implements.
2. Computes `ss = Decaps(sk, kem_ciphertext)` and derives `mu` and `rho`.
3. Computes `HMAC(mu, version || kem_ciphertext || routing_info || ad)` and
   compares it with `hmac` in constant time. If they differ, or if `Decaps`
   failed, the hop MUST reject the packet, and MUST NOT distinguish the two
   cases in anything it sends. It SHOULD NOT distinguish them in how long
   it takes to respond. An explicit `Decaps` failure is a function of the
   ciphertext alone (an invalid point), which the sender already knows, so
   the timing requirement is not a MUST.
4. Decrypts `routing_info` by XORing it with the first `R` bytes of the
   stream for `rho`.
5. Parses the frame at the front. The hop MUST reject the packet if `length`
   is not minimally encoded, or if the frame (with `next_kem_ciphertext`
   when `next_hmac` is nonzero) extends past `R` bytes.
6. Checks for a replay and records the packet; see [Replay
   protection](#replay-protection).
7. If `next_hmac` is all zero, the hop is the final node and processing
   ends.
8. Otherwise the hop forwards a packet with the same `version`,
   `kem_ciphertext = next_kem_ciphertext`, `hmac = next_hmac`, and a
   `routing_info` made of the decrypted bytes after the frame followed by
   bytes `R` through `R + s - 1` of the stream for `rho`, where `s` is the
   frame's length.

Step 8 is the same operation as BOLT #4's "append zeros, decrypt, shift",
described without the intermediate buffer.

A frame that passes the HMAC check and fails to parse can only have come
from a faulty origin node. The hop SHOULD fail the HTLC with
`invalid_onion_payload`. Such a packet is not recorded in the replay log.
That is safe, because a replay of it fails to parse again and is never
forwarded.

## Replay protection

A hop MUST NOT process the same packet twice under one KEM key. A hop that
forwards a replayed packet lets an observer of its links match the replay to
the original and follow the route.

The *replay tag* of a packet at a hop is

    replay_tag = HMAC(key = "replay", message = ss)

A hop MUST keep a log of the replay tags it has accepted, per KEM key, and
MUST reject a packet whose tag is in the log. Recording the tag and checking
for it MUST be atomic. A hop records a tag only after the HMAC check passes
and the frame parses, so that packets it rejects cannot fill the log.

Because `ad` is bound into the HMAC, a hop MAY prune a tag once the HTLC it
belongs to can no longer be replayed, for example once the `cltv_expiry` of
the HTLC that `ad` identifies has passed. This matches current practice for BOLT #4.

The tag depends only on `ss`, and so on `kem_ciphertext` and the hop's key.
Two packets with the same tag therefore carry the same ciphertext, up to
the negligible probability the KEM requirements allow. They need not be the
same packet: an origin node can pair one ciphertext with different routing
info or associated data. The log rejects the second of those too, which is
stricter than necessary and costs only an origin node that reuses its own
encapsulation.

## Returning errors

The failure-message scheme of BOLT #4 uses only each hop's shared secret, so
it carries over with no change to the `um` and `ammag` key types, the
failure packet layout, or the roles of the erring node, intermediate nodes
and origin node. The origin node tries its stored `ss[i]` in route order.

The reference implementation covers the base scheme: an HMAC-authenticated
failure, padded so that message plus padding is at least 256 bytes, with one
ChaCha20 layer per hop. The origin node accepts a failure packet of any
length from 36 bytes up. It reproduces the "Returning Errors" test vector of
BOLT #4 byte for byte (`testdata/bolt4-failure.json`), with that vector's
`attribution_data` left out.

Two things in BOLT #4 are not implemented. The origin node strips one layer
per hop of its route and stops there, where BOLT #4 recommends a fixed 27
iterations so that timing does not reveal the route's length. And
`attribution_data` is absent.

When a hop's HMAC verifies but the length fields inside do not describe the
packet, the reference implementation still reports which hop it was, with
an error, since the origin node has proof of who produced the failure.

## Composite KEMs

Two constructions build a KEM for this protocol out of other parts. Both
are optional for a suite.

### DHKEM

`DHKEM(G)` turns a Diffie-Hellman group into a KEM, as hashed ElGamal [1,
section 5.1]. It is not post-quantum. It exists to be one half of a hybrid.

- `KeyGen`: a uniform scalar `x` in `[1, q-1]` and the point `x*G`. In
  the reference implementation and the test vectors a seed is the scalar
  itself, as a fixed-length big-endian integer (32 bytes for `secp256k1`,
  48 for `secp384k1`, 64 for `secp512k1`, 66 for `P521`). For `P521` the seven high bits of the
  first byte are cleared before the seed is read, since the group order is
  just below 2^521. A seed that is zero or not below `q` is an error,
  not reduced or retried; for uniform bytes that has probability below
  2^-127 on every curve here.
- `Encaps(pk)`: draw a scalar `e` the same way, let `E = e*G`, and return
  `ct = E`, `ss = KDF(e*pk, pk, E)`.
- `Decaps(x, ct)`: reject `ct` if it is not the encoding of a point on the
  curve; return `KDF(x*ct, pk, ct)`.

with

    KDF(dh, pk, E) = SHA256("pq-sphinx/dhkem/" || name || x(dh) || pk || E)

where `x(dh)` is the x-coordinate of the Diffie-Hellman point as a
fixed-length big-endian integer.

| `name` | Point encoding | `x(dh)` |
|---|---|---|
| `secp256k1` | 33-byte compressed SEC 1 | 32 bytes |
| `secp384k1` | 48-byte x-coordinate only | 48 bytes |
| `secp512k1` | 64-byte x-coordinate only | 64 bytes |
| `P521` | 67-byte compressed SEC 1 | 66 bytes |

An x-only encoding names a point up to sign, and the x-coordinate of a
scalar multiple does not depend on that sign, so x-only Diffie-Hellman is
well defined. `secp384k1` is the 384-bit curve of [4]. It has had no
outside review and its reference implementation is not constant time; a
suite that names it is experimental.

`secp512k1` is the 512-bit member of the same family [11]: the curve
`y^2 = x^3 + 7` over the prime field of size `2^512 - 314,258,493`, which
the repository of [11] describes as the first curve the `secp384k1` rule
finds at a 512-bit field, and as a candidate. Its points use the same
x-only encoding as `secp384k1`, at 64 bytes, and a seed is read directly as
a big-endian scalar, with zero or a value not below the group order
rejected. The group order is 512 bits and `2^512` minus it is 257 bits, so
a uniform 64-byte seed is out of range with probability about 2^-255. It is
experimental in the same way as `secp384k1`: it has had no outside review,
the reference implementation makes no constant-time claim for its
variable-base scalar multiplication, and a suite that names it is
experimental. The repository of [11] states that the curve parameters are
proven in Lean and checked by a script; this repository has not checked
either claim, and nothing here is a security proof.

`P521` is NIST P-521, also called secp521r1, chosen because a proposal for
a Bitcoin cryptography upgrade [9] picks it as its curve. Its points use
the compressed SEC 1 encoding: a byte `0x02` or `0x03` for the parity of
`y`, then the 66-byte x-coordinate. `Decaps` and public key parsing MUST
reject any other prefix, including the uncompressed `0x04`, an
x-coordinate not below the field prime, and an x-coordinate with no point
on the curve. The compressed form is used rather than x-only because it is
the standard encoding other P-521 software reads, at one byte more. The
reference implementation's group operation reproduces the 521-bit test
vector of RFC 5903 [10], whose shared secret is the same x-coordinate.

### Hybrid

`Hybrid(K1, K2)` runs two KEMs side by side and is IND-CCA2 secure if either
is [2]. Its public key is `pk1 || pk2`, its ciphertext is `ct = ct1 || ct2`,
and its secret is

    ss = HMAC(ss1, label || 0x01 || ct)  XOR  HMAC(ss2, label || 0x02 || ct)

with `label = "pq-sphinx/hybrid/" || name1 || "+" || name2`. This is the
split-key PRF combiner of [2] in its general form, with HMAC as the PRF.
[1] builds its hybrids from the same paper, but its Algorithm 16 is a
two-KEM instance written differently; this document does not claim to
match it byte for byte. Each half's secret keys a PRF over both
ciphertexts, so the output is unpredictable unless both secrets are known.

The names used in labels are those the reference implementation reports:
`ML-KEM-512`, `ML-KEM-768`, `ML-KEM-1024`, `DHKEM-secp256k1`,
`DHKEM-secp384k1`, `DHKEM-secp512k1`, `DHKEM-P521`.

## Packet sizes

Derived from the output of `go run ./cmd/onionsize`, which also prints each
hop's size as a multiple of a 65-byte legacy hop and of a 132-byte TLV hop.
"Implemented" says whether the reference implementation can build packets
with the scheme. The three Kaiburr hybrids are the rows marked no: their
sizes are computed from their two halves, and they are not among the
implemented schemes.

| Scheme | Implemented | Public key | Ciphertext | Per hop |
|---|---|---:|---:|---:|
| ML-KEM-512 | yes | 800 | 768 | 900 |
| ML-KEM-768 | yes | 1,184 | 1,088 | 1,220 |
| ML-KEM-1024 | yes | 1,568 | 1,568 | 1,700 |
| Kaiburr-1792 | yes | 2,720 | 3,072 | 3,204 |
| Kaiburr-4608 | yes | 6,944 | 7,296 | 7,428 |
| Kaiburr-6144 | yes | 9,248 | 9,600 | 9,732 |
| DHKEM-secp256k1+ML-KEM-768 | yes | 1,217 | 1,121 | 1,253 |
| DHKEM-secp384k1+ML-KEM-768 | yes | 1,232 | 1,136 | 1,268 |
| DHKEM-secp384k1+ML-KEM-1024 | yes | 1,616 | 1,616 | 1,748 |
| DHKEM-secp512k1+ML-KEM-768 | yes | 1,248 | 1,152 | 1,284 |
| DHKEM-secp512k1+ML-KEM-1024 | yes | 1,632 | 1,632 | 1,764 |
| DHKEM-P521+ML-KEM-768 | yes | 1,251 | 1,155 | 1,287 |
| DHKEM-P521+ML-KEM-1024 | yes | 1,635 | 1,635 | 1,767 |
| DHKEM-secp256k1+Kaiburr-1792 | no | 2,753 | 3,105 | 3,237 |
| DHKEM-secp384k1+Kaiburr-1792 | no | 2,768 | 3,120 | 3,252 |
| DHKEM-secp384k1+Kaiburr-4608 | no | 6,992 | 7,344 | 7,476 |

Onion packet size in bytes by `max_hops`. A dash means the packet does not
fit in a 65,535-byte Lightning message beside the other 84 bytes of
`update_add_htlc`. The last column is the largest `max_hops` that does fit.

| Scheme | 4 | 6 | 8 | 10 | 15 | 20 | Max hops |
|---|---:|---:|---:|---:|---:|---:|---:|
| Classical Sphinx (BOLT 4) | 1,366 | 1,366 | 1,366 | 1,366 | 1,366 | 1,366 | 20 |
| ML-KEM-512 | 3,633 | 5,433 | 7,233 | 9,033 | 13,533 | 18,033 | 72 |
| ML-KEM-768 | 4,913 | 7,353 | 9,793 | 12,233 | 18,333 | 24,433 | 53 |
| ML-KEM-1024 | 6,833 | 10,233 | 13,633 | 17,033 | 25,533 | 34,033 | 38 |
| Kaiburr-1792 | 12,849 | 19,257 | 25,665 | 32,073 | 48,093 | 64,113 | 20 |
| Kaiburr-4608 | 29,745 | 44,601 | 59,457 | - | - | - | 8 |
| Kaiburr-6144 | 38,961 | 58,425 | - | - | - | - | 6 |
| DHKEM-secp256k1+ML-KEM-768 | 5,045 | 7,551 | 10,057 | 12,563 | 18,828 | 25,093 | 52 |
| DHKEM-secp384k1+ML-KEM-768 | 5,105 | 7,641 | 10,177 | 12,713 | 19,053 | 25,393 | 51 |
| DHKEM-secp384k1+ML-KEM-1024 | 7,025 | 10,521 | 14,017 | 17,513 | 26,253 | 34,993 | 37 |
| DHKEM-secp512k1+ML-KEM-768 | 5,169 | 7,737 | 10,305 | 12,873 | 19,293 | 25,713 | 50 |
| DHKEM-secp512k1+ML-KEM-1024 | 7,089 | 10,617 | 14,145 | 17,673 | 26,493 | 35,313 | 37 |
| DHKEM-P521+ML-KEM-768 | 5,181 | 7,755 | 10,329 | 12,903 | 19,338 | 25,773 | 50 |
| DHKEM-P521+ML-KEM-1024 | 7,101 | 10,635 | 14,169 | 17,703 | 26,538 | 35,373 | 37 |
| DHKEM-secp256k1+Kaiburr-1792 | 12,981 | 19,455 | 25,929 | 32,403 | 48,588 | 64,773 | 20 |
| DHKEM-secp384k1+Kaiburr-1792 | 13,041 | 19,545 | 26,049 | 32,553 | 48,813 | 65,073 | 20 |
| DHKEM-secp384k1+Kaiburr-4608 | 29,937 | 44,889 | 59,841 | - | - | - | 8 |

Three things follow from the table.

The ML-KEM rows reproduce the figures in [5], which is where the 132-byte
budget comes from. The total is `max_hops * (C + 132) + 33`.

A classical half is nearly free. Adding secp384k1 to ML-KEM-768 costs 48
bytes on a 1,220-byte hop, under 4%, secp512k1 costs 64, under 6%, and
P-521 costs 67, under 6%.

The message limit, not the KEM, is the binding constraint for the
high-margin schemes. Kaiburr-1792, with roughly 2.6 times the Core-SVP bits
of ML-KEM-768 [3], still reaches 20 hops in a single message, with 376
bytes to spare when hybridized with secp384k1. Kaiburr-4608 fits 8 hops,
above the 4 to 6 that [5] gives as the network's median path length. Trading
`max_hops` for security margin is therefore a real option, and it is the
reason the KEM is a parameter of this protocol.

## Security considerations

**No proof exists.** Section 6 of [1], "Security Evaluation", is a
placeholder, and its appendix headings for Verifpal, ProVerif and Tamarin
proofs are empty. This document changes the construction further (no SPRP
payload, variable-length frames, a conditional ciphertext field). The
properties below are design intent and are covered by tests where a test can
cover them. [The formal verification plan](../formal/plan.md) says how each
is to be established.

**Confidentiality and unlinkability.** A hop learns its payload, its
predecessor and its successor. An observer of two links should be unable to
tell whether two packets belong to the same route. Under a quantum attacker
this rests on the KEM's IND-CCA2 security and on ChaCha20 and HMAC-SHA256 as
a PRG and a PRF. Unlike BOLT #4, the ciphertexts for different hops are
statistically independent: there is no algebraic relation between them for
an attacker to test, so linkability does not reduce to a Diffie-Hellman
assumption.

**Integrity.** Each hop's HMAC covers the version byte, the ciphertext
addressed to it, the routing block as it receives it, and `ad`. The version
is covered so that a packet cannot be relabelled as another suite's at a
hop that, against the requirement above, uses one key for both. The
ciphertext is covered as defense in depth. A KEM that meets the
requirements above already binds the ciphertext into the secret, so a
modified ciphertext changes `mu` and fails the check on its own.

**Route length.** The final node sees the filler, which the hops before it
produced, and the unused part of the routing block. Both are
indistinguishable from random to it only if the origin node initialized the
routing block randomly. The position of a hop in the route is hidden to the
same degree as in BOLT #4: every packet of a suite has one length.

**Chosen-ciphertext exposure.** A hop is a decapsulation oracle whose answer
is one bit, HMAC accepted or not. IND-CCA2 is exactly the property that
makes this safe. An IND-CPA KEM, or a hybrid whose combiner does not
preserve CCA security, MUST NOT be used.

**Denial of service.** Decapsulation is the first step on untrusted input
and costs one public-key operation, as ECDH does today. The larger packets raise the
bandwidth and memory a peer can make a node spend per HTLC by one to two
orders of magnitude, and `max_accepted_htlcs` and channel-level limits
should be reviewed with that in mind.

**Harvest now, decrypt later.** A hybrid suite protects against a future
quantum attacker through its lattice half and against a break of the
lattice half through its classical half. A larger curve does not change the
first of these: Shor's algorithm breaks secp384k1, secp512k1 and P-521
as it breaks secp256k1, at a higher but still polynomial qubit and gate cost.

**Side channels.** Three of the four reference DHKEMs are not constant
time. The secp384k1 and secp512k1 ones use variable-time scalar
multiplication with the hop's long-term key, and the secp256k1 one calls a
library ECDH routine that makes no constant-time claim. A deployment needs
constant-time implementations of all three. The P-521 one does every scalar operation through
Go's `crypto/ecdh`, whose backend package states that its operations are
constant time; nothing in this repository has measured that. Decompressing
a point passes it through `math/big`, which makes no such claim, but the
points it handles are public.

## Not yet specified

These parts of BOLT #4 are not addressed, and each interacts with the larger
per-hop cost.

- **Route blinding.** Blinded paths derive per-hop keys by the same blinding
  that this document removes. A KEM-based replacement is needed. A design
  note, [route blinding with a KEM](../wiki/concepts/route-blinding.md),
  gives candidate constructions, none of which changes the packet layout
  defined here. Nothing in it is normative.
- **Onion messages.** They reuse the packet format with a different size
  rule and depend on route blinding.
- **Trampoline.** A trampoline onion nests inside a payload, so its hops
  are paid for out of the outer packet's `R`.
- **Attributable failures.** `attribution_data` should carry over, since it
  also uses only shared secrets, but this has not been checked.
- **Suite negotiation.** Feature bits, the `node_announcement` field for
  KEM keys, and the transition from version 0 packets.

## Differences from BOLT #4

| | BOLT #4 | This document |
|---|---|---|
| Header key material | One 33-byte ephemeral public key | One `C`-byte KEM ciphertext |
| Per-hop secret | ECDH with a key blinded at every hop | `Decaps` of a ciphertext made for that hop |
| Next hop's key material | Computed by the hop | Carried in the hop's frame |
| Routing block length | 1,300 bytes | `R`, fixed per suite |
| Initial padding | Stream from the `pad` key | Origin node's random bytes |
| HMAC input | `hop_payloads \|\| ad` | `version \|\| kem_ciphertext \|\| routing_info \|\| ad` |
| Session key | One per packet | None |
| Replay tag | Implementation defined | `HMAC("replay", ss)` |
| Failure messages | `um`, `ammag` | Unchanged |

## Test vectors

`testdata/vectors.json` holds complete routes. Each gives the KEM, the
version, `max_hops` and `R`, the associated data, and for every hop the key
seed, public key, payload, shared secret, replay tag and the serialized
packet as that hop receives it.

All randomness in a vector is the output of SHAKE-256 over the ASCII string
in `random_seed`, consumed in this order: the key seed of each hop in route
order, the encapsulation seed for each hop in route order, then the `R`
bytes of initial padding. Seed lengths are 64 and 32 bytes for ML-KEM (the
`d || z` and `m` of FIPS 203), the scalar length for a DHKEM, and the
concatenation, first half then second, for a hybrid.

An implementation is checked in two directions: building each route from
the seeds reproduces every packet, and processing each packet with the
hop's key yields the recorded payload, secret and next packet.

## References

1. David Stainton, "Post Quantum Sphinx", Cryptology ePrint Archive, Paper
   2023/1960. <https://eprint.iacr.org/2023/1960>
2. Federico Giacon, Felix Heuer, Bertram Poettering, "KEM Combiners",
   Cryptology ePrint Archive, Paper 2018/024.
   <https://eprint.iacr.org/2018/024>
3. Swechchha Adhikari, Vadim Lyubashevsky, Peter Schwabe, "Kaiburr: ML-KEM
   at (much) higher security", Cryptology ePrint Archive, Paper 2026/2730.
   <https://eprint.iacr.org/2026/2730>
4. secp384k1. <https://github.com/Roasbeef/secp384k1>
5. Olaoluwa Osuntokun, "Post Quantum Lightning: Layer by Layer", Delving
   Bitcoin, 2026.
   <https://delvingbitcoin.org/t/post-quantum-lightning-layer-by-layer/2479>
6. NIST FIPS 203, "Module-Lattice-Based Key-Encapsulation Mechanism
   Standard", 2024.
7. George Danezis, Ian Goldberg, "Sphinx: A Compact and Provably Secure Mix
   Format", IEEE S&P 2009.
8. BOLT #4, "Onion Routing Protocol".
   <https://github.com/lightning/bolts/blob/master/04-onion-routing.md>
9. "Design for a Bitcoin cryptography upgrade", Delving Bitcoin, 2026.
   <https://delvingbitcoin.org/t/design-for-a-bitcoin-cryptography-upgrade/3338>
10. D. Fu, J. Solinas, "Elliptic Curve Groups modulo a Prime (ECP Groups)
    for IKE and IKEv2", RFC 5903, 2010, section 8.3.
11. finneycurves. <https://github.com/roasbeef/finneycurves>, read at
    commit `41a059d`.
