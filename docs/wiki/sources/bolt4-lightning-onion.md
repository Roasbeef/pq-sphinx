---
title: "Source: BOLT 4 as lightning-onion implements it"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-bolt4-route-blinding.md, packet.go, process.go, crypto.go, failure.go, failure_test.go, testdata/bolt4-failure.json]
---

# Source: BOLT 4 as lightning-onion implements it

`github.com/lightningnetwork/lightning-onion` is the Go implementation of
BOLT 4's onion packet that lnd uses. It is the baseline this repository
departs from. It was read on 2026-12-05 from a local checkout at commit
`5435509`, mainly `sphinx.go`, with `crypto.go`, `packetfiller.go` and
`replaylog.go` for specifics. It is not copied into `docs/raw/`. The BOLT 4
text itself was not read for this page, so statements here are about the
implementation.

## What it does

A packet is a version byte (zero), a 33-byte secp256k1 ephemeral key, the
routing info, and a 32-byte HMAC. The routing info is 1,300 bytes for
payments (`MaxRoutingPayloadSize`), which gives the 1,366-byte packet, and
32,768 bytes for onion messages (`MaxOnionMessagePayloadSize`).

The sender derives every hop's shared secret from one session key by the
blinding recurrence (`generateSharedSecrets`), described on
[classical Sphinx blinding](../concepts/classical-sphinx-blinding.md). Keys
come from `generateKey`, HMAC-SHA256 with a label as the key. The routing
info is encrypted with ChaCha20 and authenticated with HMAC-SHA256 over the
routing info and the associated data.

A hop appends as many zero bytes as the routing info is long, generates a
keystream of twice that length, decrypts, reads its payload and the next
HMAC, and shifts. A zero HMAC marks the exit node.

## Differences in this repository

| Aspect | lightning-onion | This repository |
|---|---|---|
| Version byte | 0 | A parameter. Tests use 1 |
| Header key material | One 33-byte point, blinded per hop | One KEM ciphertext, replaced per hop |
| Next hop's key material | Computed by the hop | Carried in the hop's frame |
| Shared secrets | Chained from one session key | Independent encapsulations |
| Routing info size | 1,300 or 32,768 | A parameter, derived from the KEM and the hop cap |
| HMAC input | Routing info, associated data | Version byte, ciphertext, routing info, associated data |
| Keystream | Twice the routing info, generated up front | The routing info, then extended by the frame length |
| Padding source | A `PacketFiller`: random, blank, or derived from the session key with the `pad` label | The sender's random reader. No `pad` label |
| Replay tag | First 20 bytes of SHA-256 of the secret | HMAC-SHA256 with label `replay`, 32 bytes |
| Replay log | Stores a CLTV per tag, supports batches | In-memory set, no expiry |
| Legacy 65-byte hop format | Supported | Not supported |
| Route blinding | Supported through a blinding point | Not supported |

The key labels `rho`, `mu`, `um` and `ammag`, the label-as-HMAC-key
derivation, the BigSize-prefixed payload, the zero-HMAC terminator, the
filler computation and the failure-message layering are the same in both, by
design. See [key schedule](../concepts/key-schedule.md) and
[filler](../concepts/filler.md).

The keystream difference is an implementation choice with the same result.
Decrypting the routing info padded with zeros and then shifting gives the
same bytes as decrypting, shifting, and filling the tail with the keystream
that follows. This repo generates only the bytes it needs.

## What this repo does not carry over

lightning-onion has machinery this repo has no counterpart for: batched
replay-log transactions (`Tx`, `Batch`), packet reconstruction, blinded-hop
decryption, the HORNET code in `hornet.go`, and logging. Route blinding in
particular depends on the secp256k1 blinding this format removes; see
[open questions](../open-questions.md).

## Interoperability

For the onion packet, none. The two formats share primitives and structure
but not a wire format, and no test here runs lightning-onion.

The failure path is different. It depends only on shared secrets, and
`TestFailureMatchesBOLT4` reproduces the "Returning Errors" test vector of
BOLT 4 byte for byte, from `testdata/bolt4-failure.json` with the vector's
attribution data omitted. That vector comes from the BOLT text, not from
lightning-onion. It pins the key derivation, the `um` HMAC, the `ammag`
ChaCha20 stream over the vector's 1,060 bytes and the layering order. Two
parts of BOLT 4's failure handling are not implemented here: the fixed 27
decryption iterations and `attribution_data`. How lightning-onion handles
either was not read for this page.

The claim that the two ChaCha20 variants produce the same keystream is
argued on the [key schedule](../concepts/key-schedule.md) page. The BOLT 4
vector supports it for the first 1,060 bytes of a stream. Nothing tests it
against lightning-onion's own output.

## Route blinding

BOLT 4's "Route Blinding" section was read first-hand on 2026-12-05, from
the bolts repository at commit `c278aa9`. The points taken from it are in
[the raw note](../../raw/2026-12-05-bolt4-route-blinding.md), and
[route blinding with a KEM](../concepts/route-blinding.md) builds on them.
The file at that commit has no text on trampoline routing.
