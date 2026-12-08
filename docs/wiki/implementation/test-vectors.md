---
title: Test vectors
type: implementation
updated: 2026-12-07
sources: [vectors_test.go, testdata/vectors.json, packet_test.go, packet.go]
---

# Test vectors

`testdata/vectors.json` holds four complete routes: parameters, randomness,
keys, and the packet as each hop receives it. They exist so that a second
implementation of the format can check itself against this one, and so that
an accidental change to the wire format here fails a test.

## The vectors

Read from the file on 2026-12-07:

| Name | KEM | Hop cap | Routing info | Hops used | Packet size |
|---|---|---:|---:|---:|---:|
| ML-KEM-768, three of four hops | ML-KEM-768 | 4 | 3,792 | 3 | 4,913 |
| secp384k1 hybrid, single hop | DHKEM-secp384k1+ML-KEM-768 | 2 | 1,400 | 1 | 2,569 |
| secp256k1 hybrid, full route | DHKEM-secp256k1+ML-KEM-768 | 2 | 1,385 | 2 | 2,539 |
| P-521 hybrid, two of three hops | DHKEM-P521+ML-KEM-768 | 3 | 2,706 | 2 | 3,894 |

The first has a route shorter than its cap and an empty payload at the middle
hop. The second is a single-hop route. The third fills the routing info
exactly, with 99-byte payloads. The fourth, the only one with P-521, has a
route one hop shorter than its cap. All use version byte 1, the value the tests
use; the specification has not assigned a version.

The file was regenerated on 2026-12-05, on purpose, when the version byte
was added to the packet HMAC input. Sizes did not change. Every `packet`
field did, because every HMAC did. See [the log](../../log.md).

The fourth route was appended on 2026-12-07, on purpose, when the P-521
hybrids were added ([ADR-007](../../adr/007-p521-dhkem.md)). The first three
routes were compared before and after with `jq` and `cmp` and are byte for
byte unchanged; `git diff` shows only added lines.

## File format

The file is a JSON array. Byte strings are lowercase hex. Each vector has:

| Field | Meaning |
|---|---|
| `name` | Description |
| `kem` | Scheme name, as `kem.ByName` accepts it |
| `version` | Packet version byte |
| `max_hops` | Hop cap. The routing info is sized for this many hops at 132 bytes each |
| `routing_info_size` | The resulting routing-info length |
| `random_seed` | A string. See below |
| `assoc_data` | Associated data bound into every HMAC |
| `hops` | The hops in route order |

and each hop has:

| Field | Meaning |
|---|---|
| `key_seed` | Seed for the hop's key pair, `KeySeedSize` bytes |
| `public_key` | The hop's encoded KEM public key |
| `payload` | The data addressed to the hop |
| `shared_secret` | The secret the hop shares with the sender |
| `replay_tag` | The tag the hop records |
| `packet` | The serialized packet as this hop receives it |

So `hops[0].packet` is what the sender emits, and `hops[i+1].packet` is what
hop `i` forwards.

## Randomness

All randomness in a vector comes from one stream: SHAKE-256 with the UTF-8
bytes of `random_seed` absorbed, then squeezed continuously. The comment on
the `RandomSeed` field in `vectors_test.go` gives the order in which bytes
are drawn:

1. The key seed of each hop, in route order.
2. The encapsulation seed for each hop, in route order.
3. The routing-info padding, R bytes.

Steps 2 and 3 happen inside `NewPacket`, which reads encapsulation seeds in
its hop loop and then fills the routing info. Seed lengths are the scheme's
`KeySeedSize` and `EncapSeedSize`. For a hybrid, each seed is the classical
half's seed followed by the lattice half's.

An implementation that wants to regenerate a vector from scratch must draw in
exactly this order. One that only wants to check processing can ignore the
randomness and use `key_seed` and `packet` directly.

## How the test uses them

`TestVectors` checks both directions. It rebuilds every vector from
`vectorSpecs` and requires the result to equal the file. Then, for each
stored vector, it derives each hop's key from `key_seed`, decodes and
processes `packet`, and compares the payload, the shared secret, the replay
tag and the next packet with what the file records. The second direction
uses nothing but the file.

## Regenerating

`go test -run TestVectors -update .` rewrites the file from the current
implementation. A diff in the file after doing so means the wire format or
the randomness order changed, which must be a deliberate decision recorded
in [the log](../../log.md) and, if the format changed, in the
[specification](../../spec/pq-onion-routing.md).

## Limits

The vectors were produced by the implementation they test. They pin
behavior, they do not validate it. No vector covers ML-KEM-512, ML-KEM-1024,
the secp384k1 hybrid with ML-KEM-1024 or the P-521 hybrid with ML-KEM-1024, and none includes a failure
message.

The failure path has a vector of its own in a separate file,
`testdata/bolt4-failure.json`. It is BOLT 4's "Returning Errors" vector,
not something this code generated, and `TestFailureMatchesBOLT4` checks
against it. See [failure messages](../concepts/failure-messages.md).
