# ADR-003: Keep BOLT 4's conventions, drop the SPRP payload

Date: 2026-12-05. Status: accepted.

## Context

Stainton's KEM Sphinx is written for mix networks. It has a header and a
separate payload encrypted with a wide-block cipher, and it leaves the KDF,
stream cipher and MAC abstract. The goal here is a replacement for BOLT 4
that existing implementations can adopt.

## Decision

Everything that does not have to change stays as BOLT 4 has it: ChaCha20
with a zero nonce, HMAC-SHA256, key derivation as `HMAC(label, secret)` with
the labels `rho`, `mu`, `um` and `ammag`, BigSize-prefixed payloads inside
the routing block, and the failure-message scheme.

There is no separate payload section and so no wide-block cipher.

The initial routing-block padding comes from the origin node's random number
generator, because there is no session key to derive a `pad` stream from.

A `replay` label is added to give the replay tag a definition.

## Consequences

An implementer changes how the shared secret is obtained and where the next
hop's key material comes from, and little else. The failure path needed no
design work.

Lightning's payloads are authenticated by the header HMAC chain, as today.
The tagging-attack defense that the SPRP provides for a mix-net payload has
no counterpart to protect.

Deterministic construction needs the caller's randomness to be reproducible,
which the test vectors do with SHAKE-256.

## Considered and not done

**New labels to domain-separate from BOLT 4.** The shared secrets come from
a different primitive and cannot collide with version 0 packets' secrets, so
separation buys nothing and would fork the failure-message code.

**Deriving the padding from the first hop's secret.** It would make packets
a deterministic function of the encapsulation seeds, but the first hop could
then recompute the padding, and with it tell how much of the routing block
the route used.
