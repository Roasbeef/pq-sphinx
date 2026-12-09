---
title: Failure messages
type: concept
updated: 2026-12-08
sources: [failure.go, failure_test.go, crypto.go, testdata/bolt4-failure.json, docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md, docs/formal/lean/README.md]
---

# Failure messages

When a hop cannot forward a payment, it sends a failure back along the route.
The message has to reach the sender without telling the hops in between who
failed or why. BOLT 4 does this using only the per-hop shared secrets, and the
full Delving post notes that nothing about it changes. This page describes
the implementation in `failure.go`, which covers BOLT 4's base scheme and
reproduces BOLT 4's own test vector for it.

## Why it carries over

The scheme needs each hop to share a secret with the sender and nothing else.
It does not care whether the secret came from a Diffie-Hellman exchange or a
KEM. The [key schedule](key-schedule.md) keeps BOLT 4's `um` and `ammag`
labels for this reason.

## The packet

The failing hop builds, in `EncryptError`:

| Field | Size in bytes | Contents |
|---|---:|---|
| `hmac` | 32 | HMAC-SHA256 under the `um` key over everything after it |
| `failure_len` | 2 | Length of the failure message, big-endian |
| `failuremsg` | `failure_len` | The message |
| `pad_len` | 2 | Length of the padding, big-endian |
| `pad` | `pad_len` | Zero bytes |

`FailureDataSize`, 256, is the minimum length of message plus padding. It is
not an exact size. `EncryptError` pads a message shorter than 256 bytes up to
256 and adds no padding to a longer one, so every failure with a short
message is the same length, 32 + 2 + 2 + 256 bytes, and that length says
nothing about the failure type. A message may be as long as the two-byte
length field allows, 65,535 bytes, and the packet grows with it. A longer
message is `ErrFailureSize`.

BOLT 4 lets the failing hop pad beyond the minimum. The unexported
`encryptError` takes an explicit pad length for that case, and the BOLT 4
test vector uses it. The exported `EncryptError` always pads to the minimum.

The hop then encrypts the whole packet by XORing it with its `ammag`
keystream.

## The way back

Each hop between the failing one and the sender calls `WrapError`, which XORs
the packet with that hop's own `ammag` keystream. The operation is its own
inverse, and the packet length never changes.

## At the sender

`DecryptError` takes the secrets `NewPacket` returned, in route order, and a
packet of any length from 36 bytes up. Thirty-six bytes is a packet with an
empty message and no padding: the HMAC and the two length fields. A shorter
packet is `ErrFailureSize`.

For each hop it strips that hop's layer and checks whether the HMAC verifies
under that hop's `um` key. The first hop where it does is the origin, and
the message is read from the packet at that point.

If no HMAC verifies, the result is `ErrFailureOrigin`: the packet was
corrupted or forged somewhere on the way back, and the sender cannot tell
where.

If a hop's HMAC verifies but `failure_len` runs past the end of the packet,
`DecryptError` returns that hop's index together with `ErrFailureSize` and
no message. The hop is still attributed. The HMAC is proof of which hop
sent the malformed failure, and the sender needs the index to penalize it.
`pad_len` is not read on this side. Only the message length is checked, and
it must leave room for the two-byte `pad_len` after the message.

## Timing

The loop does not stop at the match. Every layer is stripped and every HMAC
is computed whatever the outcome, so that the time taken does not depend on
which hop failed. The doc comment states that intent. Nobody has measured
it.

The loop runs once per hop of the route, so the time taken does reveal the
route's length. BOLT 4 recommends a fixed 27 iterations to hide that. This
code does not do it, and the doc comment on `DecryptError` says so.

## What is tested

`TestFailureMatchesBOLT4` runs the code against the "Returning Errors" test
vector of BOLT 4, kept in `testdata/bolt4-failure.json`. The vector gives
five hops' shared secrets, a 320-byte failure message with 704 bytes of
padding, and the 1,060-byte packet after each hop's layer. The test builds
the failure at the last hop, wraps it through the other four, and requires
the packet to equal the vector's after every step. It then decrypts with
`DecryptError` and requires the last hop's index and the original message.
The vector is independent of this code, so the match pins the key
derivation, the ChaCha20 stream, the packet layout and the layering order to
what Lightning nodes already implement. The vector's attribution data is
left out of the file, and nothing here processes it.

`TestFailureRoundTrip` builds a five-hop route, has each hop fail in turn,
wraps the failure through the earlier hops and checks that the sender gets
the right hop index and message. It does that for an empty message, a short
one, one of exactly 256 bytes and one of 1,000 bytes, and checks the packet
length each time. It then flips one bit and checks for `ErrFailureOrigin`.

`TestFailureSizes` covers the two length errors: a message of 65,536 bytes
and a packet of 35 bytes.

`TestMalformedFailureIsAttributed` builds a failure whose length field is
`0xffff` in a short packet, authenticates it as the middle hop of three
would, and checks that `DecryptError` returns that hop's index with
`ErrFailureSize` and a nil message.

The path is also modelled in Lean ([the failure message](../../formal/lean/README.md#the-failure-message)).
Five theorems are proven over abstract streams and MACs: the round trip at
any position on a route of any length, and what the origin can be made to
conclude when a hop corrupts the return path, under the named hypothesis
that no hop closer to the origin finds its own valid HMAC. The model is
checked against `DecryptError` on 32 generated failure packets, BOLT 4's
vector among them. Writing it confirmed the point above about `pad_len`: a
body whose `pad_len` claims more padding than follows is accepted, in the
model and in Go.

## What is not here

Two things in BOLT 4's failure handling are not implemented. One is the
fixed 27 iterations described under Timing. The other is `attribution_data`,
BOLT 4's field for attributable failures. The
[specification draft](../../spec/pq-onion-routing.md) lists it as not yet
specified: it expects the field to carry over, since it also uses only
shared secrets, and says that has not been checked.

An earlier version of this page treated 256 bytes as an exact size and said
the claim that BOLT 4 pads to at least 256 bytes had not been checked. The
BOLT 4 vector now in the test suite pads a 320-byte message with 704 more
bytes, so 256 is a minimum, and the code treats it as one.
