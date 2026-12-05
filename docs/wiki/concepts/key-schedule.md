---
title: Key schedule
type: concept
updated: 2026-12-05
sources: [crypto.go, process.go, failure.go, failure_test.go, packet_test.go, kem/kem.go]
---

# Key schedule

Every hop shares one 32-byte secret with the sender, the output of the KEM.
All other keys come from that secret. This page lists them, as read from
`crypto.go`.

## Derivation

`deriveKey(label, ss)` is HMAC-SHA256 with the label as the HMAC key and the
shared secret as the message. That is BOLT 4's `generateKey`, argument order
included (compare `generateKey` in lightning-onion's `crypto.go`). Each label
yields an independent 32-byte key.

| Label | Used for | Where |
|---|---|---|
| `rho` | ChaCha20 key for the routing-info stream | `NewPacket`, `generateFiller`, `Process` |
| `mu` | HMAC-SHA256 key for the packet HMAC | `packetHMAC` |
| `um` | HMAC-SHA256 key for the failure-message HMAC | `EncryptError`, `DecryptError` |
| `ammag` | ChaCha20 key for the failure-message stream | `WrapError` |
| `replay` | Not a key. The output is the replay tag itself | `Process` |

The first four labels are BOLT 4's, kept so the
[failure-message scheme](failure-messages.md) carries over without change.
`replay` is new; see [replay protection](replay-protection.md).

BOLT 4 has a fifth label, `pad`, which derives deterministic padding from the
sender's session key. There is no session key here, since the per-hop secrets
come from independent encapsulations, so the label has no counterpart. The
sender reads padding from its random source instead.

## The stream cipher

`newStream` is ChaCha20 from `golang.org/x/crypto/chacha20` with a 12-byte
all-zero nonce. A key is used for exactly one stream, so the fixed nonce is
safe as long as shared secrets do not repeat. lightning-onion uses the
original ChaCha20 with an 8-byte zero nonce. With zero nonces and a zero
counter the two variants have the same initial state, so the keystreams
should agree until the 32-bit block counter wraps. That is an argument. The
one test that bears on it is `TestFailureMatchesBOLT4`, which reproduces
the 1,060-byte packets of BOLT 4's failure vector and so pins `deriveKey`
and the first 1,060 bytes of the `ammag` stream to what BOLT 4 specifies.
No test runs lightning-onion itself, and none goes near the counter wrap.

## The packet HMAC

`packetHMAC(ss, version, ciphertext, routingInfo, assocData)` computes
HMAC-SHA256 under the `mu` key over four inputs written in order with no
separators: the version byte, the ciphertext addressed to the hop, the
routing info as that hop receives it, and the associated data. In the
specification's notation the input is
`version || kem_ciphertext || routing_info || ad`.

The version, ciphertext and routing info have fixed lengths under a given
parameter set, so the concatenation is unambiguous and the associated data,
which comes last, can have any length.

The version byte is covered so that a packet cannot be relabelled as another
version at a hop that uses one key for two suites. Without it, such a hop
would accept a packet built for one suite as a packet of the other whenever
the two share a KEM and a routing-info size.
`TestTamperingIsDetected` checks the relabel: the same packet with its
version byte changed, processed under parameters that name the new version
and with the same key, is `ErrHMAC`. Adding the version was a wire change,
and `testdata/vectors.json` was regenerated for it on 2026-12-05.

Covering the routing info and associated data is BOLT 4's behavior. Covering
the ciphertext follows Stainton, whose MAC covers alpha and beta. BOLT 4's
HMAC does not cover the ephemeral key (lightning-onion computes it over the
routing info and associated data only). Here the coverage is defense in depth
and not what the format relies on: in every implemented scheme a changed
ciphertext already yields a different secret or an explicit rejection, which
`TestCiphertextBinding` in the `kem` package checks bit flip by bit flip. A
future scheme without that property would still have its ciphertext
authenticated by the HMAC.

## What the KEM must provide

The schedule assumes the secret is 32 bytes (`kem.SharedSecretSize`) and
uniformly random to anyone without the private key. The `kem.Scheme` contract
asks for IND-CCA2 security, because a hop hands attacker-chosen ciphertexts
to `Decapsulate` and reveals, through the HMAC check, whether the result was
the expected secret. See [the KEM interface](kem-interface.md).
