# ADR-002: The next hop's ciphertext rides in the frame

Date: 2026-12-05. Status: accepted.

## Context

Without blinding, the origin node must deliver a distinct KEM ciphertext to
every hop. Stainton's format puts the ciphertext for hop `i+1` in the
routing commands of hop `i`, in fixed-size per-hop slots. BOLT 4 has
variable-length frames and marks the final hop with a zero HMAC.

## Decision

A frame is `length | payload | next_hmac | next_ciphertext`. The ciphertext
is a fixed-position protocol field after the HMAC, not a TLV inside the
payload. The final hop's frame, the one whose `next_hmac` is zero, has no
ciphertext field.

The HMAC a hop verifies covers the version byte, the ciphertext addressed
to it, the routing info and the associated data.

## Consequences

An `n`-hop packet carries exactly `n` ciphertexts: one in the header and
`n-1` in frames. The total size is `n * (C + 132) + 33` at the default
budget, which reproduces the tables in the Delving Bitcoin post.

Frame length depends on position, so `generateFiller` works from a list of
frame lengths and not a single hop size. `frameSize` is the single
definition of the rule.

The parser has one conditional: it reads the HMAC, and only if it is nonzero
requires room for a ciphertext. `TestMalformedFrames` pins both boundaries.

Covering the ciphertext in the HMAC is redundant for every implemented
scheme, since each binds the ciphertext into the secret. It is kept so that
the packet does not silently depend on that property.

## Considered and not done

**A ciphertext in every frame, including the final one.** It makes frames
uniform and wastes one ciphertext per packet, 1,088 bytes for ML-KEM-768.

**The ciphertext as a TLV record in the payload.** It needs no format
change, but it puts a field the forwarding code must find into data that is
otherwise opaque to it.

## Addendum, 2026-12-05

The decision above first listed three HMAC inputs: the ciphertext, the
routing info and the associated data. The version byte was added in front
of them the same day, and the sentence in the decision was corrected in
place. The reason is that a packet could otherwise be relabelled as another
version at a hop that uses one key for two suites of the same geometry.
`TestTamperingIsDetected` checks the relabel. This changed bytes on the
wire, so `testdata/vectors.json` was regenerated on purpose. Nothing else
in this record changed: the frame layout and the conditional ciphertext are
as decided.
