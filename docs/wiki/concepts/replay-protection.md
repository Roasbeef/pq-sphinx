---
title: Replay protection
type: concept
updated: 2026-12-05
sources: [process.go, crypto.go, packet_test.go, vectors_test.go, docs/raw/2026-12-05-eprint-papers.md]
---

# Replay protection

A hop that processes the same packet twice forwards the same next packet
twice. An observer who can replay a packet into a node and watch its outgoing
links learns where that packet went. So every hop has to remember what it has
processed. This page covers how the code does that.

## The tag

`Process` returns a `ReplayTag` with every result: 32 bytes, computed as
`deriveKey("replay", ss)`, which is HMAC-SHA256 with the label as key and the
shared secret as message (see [key schedule](key-schedule.md)).

Two packets give the same tag at a hop exactly when they decapsulate to the
same shared secret. For an honest sender that means they are the same packet,
since each encapsulation uses a fresh seed.

Stainton's paper specifies the tag as a hash of the shared secret and requires
it to be unique across all packets processed with a given private key.
lightning-onion uses the first 20 bytes of the SHA-256 of the shared secret
(`hashSharedSecret` in its `replaylog.go`). The labelled HMAC here serves the
same purpose and keeps the tag in a different domain from the other derived
keys.

## Why the secret and not the ciphertext

It might seem simpler to remember ciphertexts. The secret is the better
choice, because it is what determines the hop's behavior. A scheme could in
principle admit two encodings that decapsulate to the same secret, and both
would then replay the same forwarding. For the schemes implemented here that
case does not arise in a way that passes the HMAC: the HMAC covers the
ciphertext, and `TestCiphertextBinding` shows a changed ciphertext changes
the secret. Tagging by secret makes the property hold without relying on
that.

## Who checks

`Process` itself does not detect replays. Its doc comment says so. Two things
sit on top of it in `process.go`.

`ReplayLog` is a one-method interface, `Record(tag) bool`, which stores a tag
and reports whether it was new. The contract requires atomicity: of two
concurrent calls with the same tag, exactly one returns true.

`Router` bundles a private key, parameters and a log. `Router.Process` calls
`Process`, returns at once if that fails, then calls `Record`, and returns
`ErrReplay` if the tag was already present.

The order matters. The tag is recorded only after the HMAC check has passed
and the frame has parsed, so a packet the hop rejects leaves no trace.
Otherwise anyone could fill a node's log with garbage.
`TestRouterRejectsReplay` checks the authentication half: a packet processed
with the wrong associated data fails with `ErrHMAC`, and the same packet
then succeeds with the right data.

A packet that authenticates and then fails to parse (`ErrFrame`) is not
recorded either. Only a faulty sender can produce one. Leaving it out of the
log is safe, because a replay of it fails to parse again and is never
forwarded. `Process` returns `ErrFrame` with no result, so
`Router.Process` never reaches `Record`; `TestRouterRejectsReplay` asserts
this with a log that counts its calls.

`TestVectors` pins the tag's value: each hop's `replay_tag` in
`testdata/vectors.json` is compared with what `Process` returns for the
recorded packet.

## The log that ships

`MemoryReplayLog` is a mutex around a map. It never removes an entry. Its doc
comment says it suits tests and short-lived processes. A real node needs a
log that survives restarts and that can be pruned. lightning-onion stores a
CLTV value beside each tag so entries can be dropped once the HTLC they belong
to has expired; nothing equivalent exists here yet. That is listed in
[open questions](../open-questions.md).

A log is tied to one private key. Rotating the key makes the old log
irrelevant, and sharing one log across keys is harmless but wasteful.

## What the associated data adds

In Lightning the associated data is the payment hash, so a packet replayed
with a different payment hash fails the HMAC before it reaches the log. That
is BOLT 4's design and it carries over unchanged.
