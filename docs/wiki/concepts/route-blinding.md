---
title: Route blinding with a KEM
type: concept
updated: 2026-12-09
sources: [docs/raw/2026-12-05-bolt4-route-blinding.md, docs/spec/pq-onion-routing.md, params.go, kem/kem.go, cmd/onionsize/main.go, docs/formal/proverif/blinding/README.md]
---

# Route blinding with a KEM

This is a design note. Nothing on this page is implemented, specified or
tested in Go. It asks whether BOLT 4's blinded paths can be rebuilt on
[KEM Sphinx](kem-sphinx.md), gives three constructions with their costs,
and says which parts of the format each one touches. Every security
statement here is an argument in prose. Construction A, the one the owner
chose, has since been modelled symbolically (see the last section), with the
limits stated there. Nothing is proven.

The short answer: it is feasible, and none of the constructions changes
the layout of the onion packet. What cannot be kept is the mechanism. BOLT 4
tweaks a node's own public key into a fresh one. A lattice KEM key cannot be
tweaked that way, so the recipient has to hand each hop a fresh key by some
other route, and that costs one extra ciphertext per blinded hop.

## What BOLT 4 does

This section is from BOLT 4's "Route Blinding" section, read on 2026-12-05
([source note](../../raw/2026-12-05-bolt4-route-blinding.md)).

The recipient picks a path to itself through nodes `N_0` to `N_r`, and an
ephemeral key `E_0`. For each node it computes an ECDH secret `ss_i` between
the current ephemeral key `E_i` and the node's key `N_i`. From `ss_i` come
three things: a key `rho_i` that encrypts that node's instructions
(`encrypted_recipient_data`), a tweak that turns `N_i` into a blinded node
id `B_i`, and the next ephemeral key `E_(i+1)`. The blinded path the sender
receives is the first node's real id, `E_0`, and for each hop `B_i` and its
encrypted instructions.

The sender builds an ordinary onion in which the blinded hops are addressed
to `B_i`. The introduction node `N_0` is addressed by its real key and finds
`E_0` in its payload (`current_path_key`). Every later hop receives its
`E_i` from the previous hop in `update_add_htlc`, beside the onion. With
`E_i` and its own private key a hop recomputes `ss_i`, applies the same
tweak to its private key so that it can decrypt an onion layer addressed to
`B_i`, decrypts its instructions, derives `E_(i+1)` and passes it on.

Three properties of this carry the design, and a replacement has to keep
them.

1. The sender can build an onion layer for a hop without learning which
   node it is.
2. Each layer is keyed by a secret that is fresh for every packet, because
   the sender picks a new session key each time. The blinded path itself is
   static and can be used for many packets: retries, the parts of a
   multi-part payment, and many onion messages to one offer.
3. Only the hop can decrypt a layer addressed to `B_i`. The recipient knows
   the tweak but not the hop's private key, and a third party who reads the
   blinded path knows neither.

## Why the mechanism does not carry over

Properties 1 and 3 together come from one fact about elliptic curves: a
public key times a scalar is another public key, whose private key is the
old private key times the same scalar. The recipient can compute `B_i` from
`N_i` without help, and the hop can compute the matching private key.

No KEM in [the interface](kem-interface.md) offers that operation, and
ML-KEM and [Kaiburr](../schemes/kaiburr.md) have nothing like it. This is
the same obstacle that removed the blinded ephemeral key from the packet
header; see [classical Sphinx blinding](classical-sphinx-blinding.md). A
chain of path keys `E_i` that each hop advances has the same problem, since
it is the same multiplication.

What a KEM does offer is a way for the recipient to send a hop a secret
that only that hop can read: a ciphertext encapsulated to `N_i`. All three
constructions below start there. The recipient computes
`(pc_i, ss_i) = Encaps(N_i)` for each hop. This page calls `pc_i` the path
ciphertext. It takes the place of the path key `E_i`.

Since path ciphertexts cannot be derived from one another, each hop has to
be told the next one. BOLT 4 already has a field for a path key that is
given and not derived, `next_path_key_override` inside the encrypted
instructions. Here that case becomes the only case: the instructions for
hop `i` contain `pc_(i+1)`, and hop `i` passes it to the next hop in
`update_add_htlc`, where the path key travels today. The sender is given
only `pc_0`, for the introduction node's payload.

## Construction A: a delegated key

The recipient derives a whole KEM key pair for each hop from the secret it
shares with that hop:

```text
(pc_i, ss_i)   = Encaps(N_i)
rho_i          = KDF("rho", ss_i)
(bpk_i, bsk_i) = DeriveKeyPair(Expand("blinded_node_key", ss_i))
```

`bpk_i` is the blinded node id. The blinded path lists `bpk_i` and the
encrypted instructions for each hop, and the sender encapsulates to `bpk_i`
exactly as it would to a node's real key. A hop that receives `pc_i`
decapsulates it with its node key, derives `bsk_i` the same way, and
processes the onion with `bsk_i` in place of its own key.

`DeriveKeyPair` is already part of `kem.Scheme`, so this works for every
scheme, hybrids included, with no scheme-specific code. `Expand` stretches
the 32-byte secret to the scheme's `KeySeedSize`. Under a hybrid suite
nothing falls back to the classical half alone: the path ciphertext is a
hybrid encapsulation to the hop's hybrid node key, the derived pair is a
hybrid key pair (`kem/hybrid.go` splits the seed and derives each half from
its own part), and the sender's encapsulation to it is hybrid.

Against the three properties: the sender learns `bpk_i`, which is a
function of a secret it does not have, so it learns nothing about `N_i`
from it (property 1). The sender's encapsulation to `bpk_i` is fresh for
every packet, so the path is reusable and the replay log sees a new secret
each time (property 2). A third party who reads the blinded path gets
public keys only (property 3, in part).

Property 3 does not hold against the recipient. It knows `ss_i`, so it
knows `bsk_i` and could decrypt the layer of any hop on its own path if it
saw the packet. In BOLT 4 it could not. The argument that this is
acceptable: the recipient is the final destination of that path, the
instructions in those layers are ones it wrote, and the only sender-written
data in the blinded section is the final payload, which is addressed to it.
That argument has not been tested against onion messages over paths joined
from two different creators, which BOLT 4 allows.

## Construction B: a delegated seed

The same as A, except that the blinded path carries the 32-byte seed
`Expand`'s input is derived from, in place of the public key:

```text
seed_i         = KDF("blinded_node_seed", ss_i)
(bpk_i, bsk_i) = DeriveKeyPair(Expand("blinded_node_key", seed_i))
```

The sender derives `bpk_i` itself and encapsulates to it. The path is
smaller by one public key per hop, less 32 bytes.

The cost is property 3 against everyone who holds the blinded path, since
they can derive `bsk_i` too. Whether that matters depends on who holds it.
A path inside a BOLT 12 invoice is sent to one payer. A path inside an
offer is public, and onion messages travel over it. With construction B, a
node on such a path that has also seen the offer can decrypt the layers of
every hop after it. For an invoice request that means reading what the
payer sent to the recipient, including the payer's reply path, and being
able to rewrite it. That rules B out for any path that is published.

## Construction C: the recipient's ciphertext as the onion's ciphertext

A and B put two ciphertexts on the wire for each blinded hop: the
recipient's `pc_i`, and the sender's encapsulation to the delegated key.
Construction C uses one. The sender places `pc_i` itself in the packet as
that hop's `kem_ciphertext`, and the recipient gives the sender the secret
that goes with it:

```text
s_i      = KDF("blinded_onion", ss_i)        given to the sender
hop key  = KDF("blinded_hop", s_i || n_i)    n_i fresh per packet
```

The nonce `n_i` is what restores property 2. Without it every packet over
the path would produce the same secret at hop `i`, and the
[replay log](replay-protection.md) would reject every packet after the
first. The sender puts `n_i` in the payload of hop `i - 1`, which passes it
on in `update_add_htlc`. A previous hop that alters the nonce only causes
the HMAC check to fail.

This is the cheapest construction on the wire: a blinded hop costs the same
as any other hop plus 32 bytes, and it needs no key generation. It has B's
weakness, for the same reason: whoever holds the blinded path holds `s_i`.
It also changes how a hop on a blinded path derives its secret, where A and
B leave "Onion decryption" in the spec untouched.

## A construction that does not work

The recipient could build the blinded section of the onion itself and give
the sender a finished packet to wrap. It knows every key, so no blinding is
needed. It fails property 2. The finished packet contains fixed
ciphertexts, so every hop would see the same secret on the second use, and
the replay log would reject it. Each retry and each part of a multi-part
payment would need its own packet from the recipient. The sender also could
not put anything in the final payload, which is where BOLT 4 has it state
the amounts.

## Costs

The public key and ciphertext sizes are from `make sizes`. Everything else
in this table is arithmetic on those two numbers, the 132-byte frame budget
and the 65,533-byte limit, using the formula in `MaxHops` in `params.go`.
Nothing here was measured on a built packet. The path column leaves out the
encrypted instructions' own contents, which BOLT 4 also has.

| Scheme | Path bytes per hop, A | Path bytes per hop, B or C | Onion bytes per blinded hop, A or B | Ordinary hop |
|---|---:|---:|---:|---:|
| ML-KEM-768 | 2,272 | 1,120 | 2,308 | 1,220 |
| ML-KEM-1024 | 3,136 | 1,600 | 3,268 | 1,700 |
| DHKEM-secp256k1+ML-KEM-768 | 2,338 | 1,153 | 2,374 | 1,253 |
| DHKEM-secp384k1+ML-KEM-1024 | 3,232 | 1,648 | 3,364 | 1,748 |
| Kaiburr-1792 | 5,792 | 3,104 | 6,276 | 3,204 |

In BOLT 4 a blinded hop costs 33 bytes in the path plus its instructions.

In A and B the path ciphertext for a hop rides in the previous hop's
payload, inside the instructions, so the onion carries two ciphertexts per
blinded hop. A path of three blinded hops adds three ciphertexts to the
onion: `pc_0` in the introduction node's payload, and `pc_1` and `pc_2`
inside the instructions of the first two hops. That lowers the number of
hops that fit in one message:

| Scheme | Max hops today | Max hops with a 3-hop blinded path, A or B |
|---|---:|---:|
| ML-KEM-768 | 53 | 51 |
| ML-KEM-1024 | 38 | 35 |
| DHKEM-secp256k1+ML-KEM-768 | 52 | 49 |
| DHKEM-secp384k1+ML-KEM-1024 | 37 | 34 |
| Kaiburr-1792 | 20 | 17 |

The Kaiburr-1792 row is the one that changes a conclusion drawn elsewhere.
[The size tables](packet-sizes.md) show it fitting exactly 20 hops. A
20-hop route that ends in a three-hop blinded path would need 73,329 bytes
and does not fit.

The path ciphertext also travels beside the onion in `update_add_htlc`, so
that message grows by one ciphertext on every blinded hop. If the onion and
that field share the message limit, the largest onion a blinded hop can
forward is smaller by one ciphertext, which is one hop fewer for every
scheme in the table. Whether they share it depends on how the field is
encoded, which is not decided.

A hop on a blinded path does one extra decapsulation and one key
generation per packet in A and B. The key generation can be cached against
the path ciphertext, since a path is reused. No scheme has been benchmarked
in this repository, so no figure is given.

## What changes, by construction

| | A | B | C |
|---|---|---|---|
| Layout of the onion packet | no change | no change | no change |
| "Onion decryption" in the spec | no change: the hop substitutes a key | no change | changed: a blinded hop mixes a nonce into its secret |
| Payload fields | path ciphertext in place of `current_path_key` | same | same, plus a nonce for the next hop |
| `update_add_htlc` | path ciphertext in place of `path_key` | same | same, plus a 32-byte nonce |
| `blinded_path` encoding | a KEM public key per hop, one ciphertext at the top | a 32-byte seed per hop | a 32-byte secret and a ciphertext per hop |
| Instructions | always carry the next path ciphertext | same | not needed for the ciphertext |
| Test vectors in `testdata/` | unaffected | unaffected | unaffected, but new processing to cover |

None of the three invalidates the packet format in the spec or the existing
vectors. That was the risk this note was written to check.

## Decision

The owner chose construction A on 2026-12-05, and confirmed that blinded
paths stay hybrid under a hybrid suite. It is recorded as
[ADR-005](../../adr/005-route-blinding-by-delegated-key.md). The
recommendation below is kept as it was written before the choice.

## Recommendation

Construction A as the general mechanism. It is the only one that keeps a
published path safe to read, it needs nothing from a KEM beyond the
interface that exists, and it leaves the processing rules alone. Its cost
is bytes, and the tables say how many.

Construction C is worth keeping in view for paths given to a single payer,
where its weakness has no obvious use and its cost is close to nothing. Two
mechanisms are more to specify and to get wrong than one, so this is a
question for the owner and not a recommendation.

## Open points

- The node key `N_i` would decapsulate two kinds of ciphertext, onion
  ciphertexts and path ciphertexts. The labels above keep the derived keys
  apart. Whether a node should hold a separate key for path ciphertexts is
  undecided. The spec currently says a KEM key serves one suite only.
- A hop must refuse to process an onion with its own key when a path
  ciphertext came with it, as BOLT 4 requires for `path_key`. Otherwise a
  sender can test a guess at a hop's identity.
- In construction C the sender holds every path ciphertext, each made for
  a node whose identity is meant to stay hidden. Whether a ciphertext
  reveals the key it was made for is a property the KEM requirements in the
  spec do not ask for today, and C would need it. A and B expose only
  `pc_0` to the sender, and the introduction node is public anyway.
- Failure handling inside a blinded path is assumed to carry over, since
  BOLT 4 replaces those failures at the introduction node. Not checked.
- Construction A, as ADR-005 chose it, is modelled symbolically in
  [ProVerif](../../formal/proverif/blinding/README.md), on a path with one
  blinded hop between the introduction node and the recipient. Payload
  secrecy, secrecy of the delegated keys, integrity of the encrypted
  recipient data and identity hiding of the blinded hop all come out true
  with ideal primitives, and a recipient can read the layers of its own
  path's hops, as argued above. The identity hiding result assumes the
  introduction node's outgoing link is unobserved. The model found that a
  specification should make a node treat a path ciphertext beside the
  onion differently from one inside its payload. Lengths, real KEM
  anonymity, the hybrid `DeriveKeyPair`, fallback to the node key and
  failure messages are outside it, as its README lists. Constructions B
  and C are not modelled.
- Onion messages are not implemented here, and they are where published
  paths matter most. The weakness of B and C was argued from BOLT 4's
  description of them, not from an implementation.

## Related: trampoline

Trampoline routing does not depend on key blinding, so the obstacle on
this page does not apply to it. See
[open questions](../open-questions.md).
