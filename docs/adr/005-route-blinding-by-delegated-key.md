# ADR-005: Route blinding by a delegated KEM key

Date: 2026-12-05. Status: accepted as the direction. Not specified, not
implemented.

## Context

BOLT 4's blinded paths tweak a node's public key into a fresh one that only
that node can use. A lattice KEM key cannot be tweaked, so the mechanism
does not carry over to this format. The design note
[route blinding with a KEM](../wiki/concepts/route-blinding.md) gives three
replacements and what each costs. The owner chose among them on 2026-12-05.

## Decision

Blinded paths use the note's construction A. For each hop on the path the
recipient encapsulates to the hop's node key, and from the shared secret
derives the key that encrypts the hop's instructions and a whole KEM key
pair for the hop, with the scheme's `DeriveKeyPair`. The blinded path
carries the derived public key as the blinded node id. The sender
encapsulates to it as it would to any node key. The hop decapsulates the
recipient's ciphertext with its node key, derives the same private key, and
processes the onion with it. Each hop's instructions carry the next hop's
ciphertext, since one cannot be derived from another.

The construction is stated against `kem.Scheme` and names no scheme. Under
a hybrid suite every part is hybrid: the recipient's ciphertext is a hybrid
encapsulation to the hop's hybrid node key, the derived pair is a hybrid
key pair, and the sender's encapsulation to it is hybrid. The owner
confirmed on 2026-12-05 that blinded paths stay hybrid.

## Consequences

The layout of the onion packet does not change, and neither do the test
vectors. What has to be specified is outside the packet: the encoding of a
blinded path, a payload field and an `update_add_htlc` field that carry a
ciphertext where BOLT 4 carries a path key, and the labels for the derived
keys.

The onion carries one extra ciphertext per blinded hop, and a blinded path
costs a public key and a ciphertext per hop. The note's tables give the
figures, which were computed and not measured. Kaiburr-1792 fits 20 hops
alone and 17 on a route ending in a three-hop blinded path.

A hop on a blinded path does a second decapsulation and a key generation
for each packet. Nothing has been benchmarked.

The recipient knows the private key of every hop on its own path, which it
does not in BOLT 4. The note argues that this is acceptable. That argument
has not been modelled.

For a hybrid, `DeriveKeyPair` splits its seed and derives each half's key
from its own part. Both parts come from one shared secret through an
expansion function, so that function has to be a pseudorandom function for
the two halves to be independent. The property that the result holds when
either half does is argued, not proven: the shared secret comes from a
hybrid encapsulation, and the sender's encapsulation is to a hybrid key.

## Open questions

Whether a node holds a separate key for the recipient's ciphertexts, or
uses its onion key for both with distinct labels.

Whether a second, cheaper mechanism for a path given to a single payer
(the note's construction C) is worth specifying beside this one.

## Addendum, 2026-12-08

The construction is now modelled symbolically, with ideal primitives, in
[the ProVerif blinding model](../formal/proverif/blinding/README.md). The
decision above is unchanged.

## Considered and not done

**A delegated seed (construction B).** The path carries a seed in place of
the public key. Smaller, but anyone who holds the path can decrypt the
layers of its hops, which rules it out for a path published in an offer.

**The recipient's ciphertext as the onion's ciphertext (construction C).**
The cheapest on the wire. It has the same weakness as B and changes how a
blinded hop derives its secret. Left as an open question above, not
rejected.

**The recipient building the blinded section of the onion.** Every reuse
would repeat the same ciphertexts, and the replay log would reject it.

**Keeping elliptic curve blinding for the classical half of a hybrid.**
It would hide the hop only from an adversary that cannot break the curve,
which is not the adversary this format is for.
