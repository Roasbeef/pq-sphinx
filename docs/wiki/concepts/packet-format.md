---
title: Packet format
type: concept
updated: 2026-12-05
sources: [packet.go, params.go, process.go, crypto.go, packet_test.go]
---

# Packet format

The wire layout of an onion packet and of the frames inside it, as the code
implements it on 2026-12-05. The normative text is the
[specification draft](../../spec/pq-onion-routing.md). This page describes the
code, and if the two disagree, one of them has a bug.

## The packet

A serialized packet is four fields with no separators (`Packet.Encode` in
`packet.go`):

| Field | Size in bytes | Contents |
|---|---:|---|
| `version` | 1 | Format version. A hop rejects any value but the one its parameters name |
| `ciphertext` | C | KEM ciphertext addressed to the hop that will process this packet |
| `routing_info` | R | The hop frames, encrypted in layers |
| `hmac` | 32 | HMAC-SHA256 over `version`, `ciphertext`, `routing_info` and the associated data |

C is the KEM's ciphertext size. R is `Params.RoutingInfoSize`. Both are fixed
for a given parameter set, so every packet under those parameters has the
same length, `1 + C + R + 32`, wherever it is on the route. `DecodePacket`
rejects any other length.

## The frame

Once a hop decrypts the routing info, the frame addressed to it is at the
front (`frameSize` in `packet.go` and the parsing in `Process`):

| Field | Size in bytes | Contents |
|---|---:|---|
| `length` | 1, 3, 5 or 9 | BOLT 1 BigSize length of the payload, minimally encoded |
| `payload` | `length` | Opaque data for this hop. A TLV stream in Lightning |
| `next_hmac` | 32 | The `hmac` field of the packet to forward, or all zero at the final hop |
| `next_ciphertext` | C | The `ciphertext` field of the packet to forward. Absent at the final hop |

A non-minimal BigSize is rejected (`readBigSize` in `crypto.go`). A payload
may be empty: the code accepts a length of zero, and the committed test
vectors include one. Whether the specification should forbid that, as BOLT 4
gives lengths 0 and 1 special treatment for legacy reasons, is a spec
decision.

A frame that would run past the end of the routing info is `ErrFrame`. Only a
sender that authenticated a bad frame can cause that, since parsing happens
after the HMAC check. `TestMalformedFrames` and `TestSmallRoutingInfo` pin
the boundaries, and `FuzzFrame` feeds the parser arbitrary authenticated
plaintext at the smallest routing-info sizes.

## Sizing the routing info

`RoutingInfoSize(C, maxHops, frameSize)` in `params.go` returns
`maxHops * frameSize + (maxHops - 1) * C`. Here `frameSize` is the budget for
`length`, `payload` and `next_hmac` together. `NewParams` uses
`DefaultFrameSize`, which is 132, so with the default a payload can be 99
bytes at every hop of a maximum-length route (1 byte of length, 99 of
payload, 32 of HMAC).

Substituting into the packet length gives `maxHops * (C + 132) + 33`. That is
the formula behind the size table in the Delving post, and
`TestPacketSizesMatchPost` checks all eighteen of the post's cells against
it. See [packet sizes](packet-sizes.md).

The budget is shared, not per hop. A route with fewer hops can give each one a
larger payload, as long as the frames together fit in R. `NewPacket` checks
that sum before doing any public-key work and returns `ErrRoute` if it is too
large.

`Params.Validate` refuses a parameter set whose packet exceeds 65,533 bytes,
the most a Lightning message can carry after its two-byte type. It also
refuses a `RoutingInfoSize` below `9 + HMACSize`, which is 41 bytes: the
smallest size that holds one frame with the longest BigSize prefix. The
frame parser subtracts the prefix length and the HMAC length from R before
comparing against the payload length as an unsigned value, and the floor is
what keeps that subtraction from going negative for a degenerate size.
`TestParamsValidate` checks that 40 is refused and 41 accepted.

Both `NewPacket` and `Process` call `Validate` before anything else and
return `ErrParams` if it fails. `TestSmallRoutingInfo` checks that
`Process` does.

## What is not on the wire

The associated data is bound into every hop's HMAC and never transmitted. In
Lightning it is the payment hash. A hop that supplies different associated
data gets `ErrHMAC`.

The KEM scheme is not named in the packet either. The version byte and the
parameters the hop is configured with imply it. See
[open questions](../open-questions.md) on mixed-suite routes.
