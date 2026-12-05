# ADR-004: Split-key PRF combiner and hashed-ElGamal DHKEM

Date: 2026-12-05. Status: accepted, with an open question.

## Context

A hybrid suite needs a classical KEM and a way to combine two KEMs that
keeps IND-CCA2 security when only one half is secure. Stainton's paper
specifies both: an ad hoc hashed-ElGamal adapter from Diffie-Hellman to a
KEM, and the split-key PRF combiner of Giacon, Heuer and Poettering.

## Decision

`kem.dhkem` is hashed ElGamal: the ciphertext is an ephemeral public key
and the secret is `SHA256(label || dh_x || recipient_pk || ephemeral_pk)`.
It is generic over a small `dhGroup` interface, with secp256k1 (33-byte
compressed points) and secp384k1 (48-byte x-only points).

`kem.hybrid` concatenates keys and ciphertexts and derives the secret as
`HMAC(ss1, label || 1 || ct) XOR HMAC(ss2, label || 2 || ct)`, where `ct` is
both ciphertexts.

## Consequences

A classical half costs 33 or 48 bytes per hop, under 4% on top of
ML-KEM-768.

The secp384k1 half inherits that library's status: experimental, unreviewed
and variable time in scalar multiplication with the long-term key.

## Open question

The combiner follows the paper this project builds on. Whether its security
proof holds in the quantum random oracle model, and whether a single-hash
combiner in the style of X-Wing would be preferable, is not settled. It is
item 4 of the [formal verification plan](../formal/plan.md), and is tracked
in <https://github.com/Roasbeef/pq-sphinx/issues/1>.

## Considered and not done

**Keeping blinding for the classical half.** The elliptic curve half could
use one blinded key for the whole route, saving 33 or 48 bytes per hop. It
would bring back the two-operation processing and the second code path this
design removes, for a saving of a few percent.

**HPKE's DHKEM (RFC 9180).** It is specified for NIST and CFRG curves and
would need new suite definitions for secp256k1 and secp384k1 either way.
