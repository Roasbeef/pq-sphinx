---
title: The filler
type: concept
updated: 2026-12-05
sources: [packet.go, process.go, packet_test.go, docs/formal/lean/PqSphinx/Filler.lean, docs/formal/lean/README.md]
---

# The filler

The filler is the run of bytes at the tail of the routing info when the final
hop receives it. The sender does not choose those bytes, but it has to know
them, because the final hop's HMAC covers them. This page walks through
`generateFiller` in `packet.go`.

## Where the bytes come from

Each forwarding hop removes its frame from the front of the routing info. To
keep the routing info at R bytes, it extends the tail by the same number of
bytes. `Process` does that by running the hop's "rho" keystream past offset R:
the stream cipher object that decrypted the R bytes of routing info is kept,
and its next bytes are written into the gap at the end. That is the same as
decrypting a routing info that had been padded with zeros, which is how
BOLT 4 and Stainton's paper describe it.

So after hop 0, the last `s0` bytes of the routing info are keystream from
hop 0, where `s0` is the size of hop 0's frame. Hop 1 then decrypts the whole
routing info, including those bytes, and appends `s1` bytes of its own
keystream. By the time the packet reaches the final hop, the tail holds
`s0 + s1 + ... ` bytes, one segment per earlier hop, each encrypted again by
every hop after the one that introduced it.

## The computation

`generateFiller` replays that history. It takes R, the frame sizes and the
shared secrets, and loops over every hop except the last:

```go
start := routingInfoSize - len(filler)
filler = append(filler, make([]byte, frameSizes[i])...)

stream := keystream(
        deriveKey(labelRho, &secrets[i]),
        routingInfoSize+frameSizes[i],
)
xorBytes(filler, stream[start:])
```

Before hop `i`, the filler so far occupies the last `len(filler)` bytes of the
routing info, so it starts at offset `R - len(filler)`. That is `start`. The
hop's keystream covers offsets 0 to R for the decryption and then
`frameSizes[i]` more for the extension. The filler grows by `frameSizes[i]`
zero bytes, and the whole thing is XORed with the keystream from `start`
onward: the old part gets re-encrypted, and the new zeros become raw
keystream.

After the loop the filler is as long as the sum of every frame size but the
last.

## Where it is used

`NewPacket` wraps the layers from the final hop outward. On the first
iteration, for the final hop, it shifts the frame in, XORs the "rho"
keystream, and then overwrites the tail with the filler:

```go
if i == numHops-1 {
        copy(routingInfo[riSize-len(filler):], filler)
}
```

The overwrite comes after the XOR, because the filler is what the final hop
will see in ciphertext form, before its own decryption. The final hop's HMAC
is then computed over that routing info. As each earlier layer is added, the
shift pushes bytes off the end and the XOR re-encrypts the rest, which undoes
one step of the replay above. The tail the first hop sees is whatever falls
out, and it does not need to be anything in particular.

## Why the frames must fit

The final hop's frame sits at the front of its routing info and the filler
sits at the back. If the two overlapped, the overwrite would destroy part of
the frame. `NewPacket` rejects a route whose frame sizes sum to more than R,
and that sum is exactly the final frame plus the filler, so the two never
overlap. A route that fills R to the byte leaves no gap at all, and
`TestEndToEnd` runs that case for every scheme at 20 hops.

## The space in between

When a route is shorter than the maximum, there is a gap between the final
frame and the filler. `NewPacket` starts the routing info as R random bytes
from the sender's reader, so the gap holds random data under one layer of
encryption. If it held zeros, the final hop could measure the gap and learn a
bound on the route length. lightning-onion does the same with its packet
filler (see [the BOLT 4 source page](../sources/bolt4-lightning-onion.md)).
`TestPaddingIsRandom` builds a one-hop packet from two different random
sources, decrypts the routing info as the final hop would, and checks that
the bytes after the frame differ between the two and are not all zero.

## How it is checked

No test inspects the filler directly. If it were wrong by one byte, the final
hop's HMAC would fail, and for a multi-hop route so would the end-to-end walk.
`TestEndToEnd`, `TestRandomRoutes` and `TestVectors` all exercise it, the
property test with random frame sizes.

The filler is also proven correct, over a hand-written Lean model of
`generateFiller`, the wrap loop and the forwarding branch of `Process`
([Lean model](../../formal/lean/README.md), property P2). The proof rests on
one invariant: at every hop, the routing info that hop receives ends in the
filler of the hops before it, as `generateFiller` would compute it after
that many iterations. A forwarding hop drops its frame from the front and
appends its own keystream at the back, and the invariant says the next
hop's routing info already holds exactly that keystream there. The theorem
holds for any keystream and any frame lengths that fit in R, and it needs
nothing of the frame parser. The model also reproduces the filler of all
three routes in `testdata/vectors.json`. It is a transcription, not an
extraction, so it shows the algorithm is right and the vectors show the Go
agrees on those routes.
