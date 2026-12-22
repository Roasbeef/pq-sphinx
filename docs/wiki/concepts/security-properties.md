---
title: Security properties
type: concept
updated: 2026-12-21
sources: [docs/adr/008-secp512k1-dhkem.md, docs/formal/lean/README.md, docs/formal/proverif/README.md, docs/formal/easycrypt/README.md, packet.go, process.go, failure.go, kem/kem.go, kem/hybrid.go, kem/dhkem.go, packet_test.go, failure_test.go, kem/kem_test.go, docs/raw/2026-12-05-eprint-papers.md, docs/raw/2026-12-05-owner-direction.md]
---

# Security properties

What the format is meant to guarantee, and for each property how much support
it has today. Four kinds of support appear: argued in prose, tested, checked
in a model, and proven in a model. As of 2026-12-09 the functional properties
have proofs over hand-written models: the round trip, the filler and parser
safety (P1 to P3 of the plan) in Lean
([Lean model](../../formal/lean/README.md)), and `Process` against the
model's `peel` on the Go code itself, under named contracts
([Goose proofs](../../formal/goose/README.md)). Integrity, payload secrecy,
replay safety, failure attribution, layer unlinkability and tail
indistinguishability are checked symbolically in ProVerif over models with
ideal primitives ([header model](../../formal/proverif/README.md),
[unlinkability](../../formal/proverif/unlinkability.md)). The hybrid's
robustness is bounded in EasyCrypt and in Lean over VCV-io for classical
adversaries, and integrity and payload secrecy are bounded the same way for
one hop with one honest packet. Each of these is a statement about a model
and its stated assumptions, not a proof about the scheme, so no security
property of the whole format is proven. The
[formal plan](../../formal/plan.md) describes the rest, following the
owner's direction to use tools such as Lean, P, PlusCal and ProVerif
([owner direction](../sources/owner-direction.md)), and
[one page](../formal-verification.md) lists every result in this repository
and its siblings with its limits.

## No proof to inherit

It would be convenient to cite a proof of KEM Sphinx. There is none in the
source. Section 6 of Stainton's paper, "Security Evaluation", reads in full:
"Proof of equivalence to the classical Sphinx goes here." Appendix II has
three headings, for Verifpal, ProVerif and Tamarin proofs, with nothing under
them. See [the source page](../sources/stainton-pq-sphinx.md). The original
Sphinx paper has a proof, but for a format with blinding and a different
payload design, and this repo also departs from Stainton's construction in
the ways listed on the [KEM Sphinx](kem-sphinx.md) page.

## The properties

| Property | Meaning | Status |
|---|---|---|
| Correctness | Every hop of an honestly built packet recovers its payload, and only the last is told it is final | Tested. Proven in Lean over a model |
| Integrity | A hop releases no routing data from a modified packet | Tested for single-bit changes, argued in general. Checked symbolically in ProVerif over a model with ideal primitives. For one hop and one honest packet, bounded in EasyCrypt for classical adversaries by the KEM, key derivation and MAC advantages ([one honest hop](../../formal/easycrypt/README.md#one-honest-hop)) |
| Context binding | A packet is rejected under different associated data, at a different hop, or relabelled as another version | Tested. The associated-data case is checked symbolically in ProVerif over a model with ideal primitives |
| Replay detection | A hop can recognize a packet it has processed | Tested, given a correct log. Checked symbolically in ProVerif over a model with ideal primitives, with the log as an assumption |
| Link unlinkability | An observer of two links cannot match an incoming packet to an outgoing one by content | Tested weakly: no window of a forwarded packet matches the incoming one. Checked as layer unlinkability, an equivalence in ProVerif over ideal primitives, on routes of two and three hops with one honest hop ([unlinkability](../../formal/proverif/unlinkability.md#the-games)). Not computational, not at more than three hops, not with frames of different lengths |
| Route-length hiding | A hop learns nothing about its position or the route length beyond what BOLT 4 leaks | One test of the padding. Checked as tail indistinguishability, an equivalence in ProVerif over ideal primitives, with a corrupt final hop on routes of two and three hops, where zero padding is shown to fail ([unlinkability](../../formal/proverif/unlinkability.md#route-length-hiding-p7)). That the random padding and the keystream filler look alike for frames of different lengths rests on the stream cipher being a PRG and is argued, not modelled |
| Confidentiality of payloads | Only the addressed hop reads its payload | Argued. Checked symbolically in ProVerif over a model with ideal primitives. For one hop and one honest packet, bounded in EasyCrypt for classical adversaries by the KEM, key derivation and stream advantages |
| Post-quantum security | The above hold against a quantum attacker | Argued, conditional on the KEM |
| Hybrid robustness | A hybrid holds if either half does | Machine checked for classical adversaries over a model of the combiner, in EasyCrypt and in Lean over VCV-io, assuming the halves' own IND-CCA security and HMAC as a PRF ([hybrid KEMs](hybrid-kems.md)) |
| Failure attribution | The sender identifies the failing hop, and intermediate hops cannot | Correctness tested, including against BOLT 4's vector. Checked symbolically in ProVerif over a model with ideal primitives. Proven in Lean over a model of the failure path: an honest failure is attributed to its hop, and a corrupting hop can shift blame only to itself or farther from the origin, assuming no forgery of a closer hop's HMAC ([Lean model](../../formal/lean/README.md#the-failure-message)). Privacy argued |

The ProVerif model has limits, as its README states them. It has one honest
hop and routes of one to three hops, and the adversary holds every other key.
The KEM, the HMAC and the stream cipher are ideal and messages are terms, not
bytes. The replay log is an assumption (a tag is recorded by at most one run of
the hop), so the replay result says only that the forward is guarded by the
log. Malleability of the stream cipher is partial: the adversary can replace a
field whose contents it knows, one layer deep, but flipping bits of an unknown
field is not expressed. The model says nothing about a quantum adversary. Unlinkability is not in it;
it has its own models, whose limits are below.

The unlinkability models state layer unlinkability (five games) and tail
indistinguishability (three games) as ProVerif equivalences, with one
challenge, one honest hop and routes of two and three hops. The routing info
is four equal slots, so frame lengths and BigSize are absent. The adversary
can replace a slot but cannot XOR a chosen difference into it, which the
[Tamarin model](../../formal/tamarin/README.md) covers for integrity only. The
primitives are ideal, and timing, dropping and probing are left out. The
tail results for the three broken HMAC variants end "cannot be proved" with
no trace, which says nothing either way. Nothing here is a computational bound
for P6 or P7; that is step 4 of the plan and is not done.

## Notes on each

**Correctness.** `TestEndToEnd` covers all seventeen schemes at 1, 2, 5 hops and
at the largest length that fits, 20 for most schemes and 8 and 6 for Kaiburr-4608 and Kaiburr-6144. `TestRandomRoutes` is a property test over random hop counts and
payload lengths. `TestVectors` pins the bytes. The Lean model proves the
round trip for every route that fits, any keystream and any HMAC, assuming
the tag of each packet built for a hop after the first is not all zero; a
zero `next_hmac` marks the final hop, so such a tag would end the route
early, with probability about `2^-256` per forwarding hop for HMAC-SHA256
under a key the attacker does not know. The model is a hand transcription of the Go code, and
it reproduces the four committed routes.

**Integrity.** `TestTamperingIsDetected` flips one bit at every thirteenth
byte of a packet and at its last byte, at the first hop and at a later hop,
under ML-KEM-768 and a hybrid. Every flip is rejected with `ErrHMAC` (or
`ErrVersion` for byte zero, which `DecodePacket` refuses). `FuzzProcess`
asserts the same for arbitrary input. The HMAC covers the version byte, the
ciphertext, the routing info and the associated data. The general claim
rests on HMAC-SHA256 being a secure MAC under a key the attacker cannot
derive, which in turn rests on the KEM.

After authentication the only untrusted input left is the frame, which a
malicious sender controls. `TestMalformedFrames` and `TestSmallRoutingInfo`
check the parser's bounds, the Lean model proves that a parse which
succeeds names only bytes inside the routing info (P3), and `FuzzFrame`
feeds it arbitrary authenticated plaintext at the smallest routing-info sizes `Params.Validate` allows,
requiring that it never panics and fails only with `ErrFrame`.
`Process` calls `Validate` itself, so a parameter set below the 41-byte
floor is `ErrParams` and never reaches the parser.

**Context binding.** The same test processes the right packet with other
associated data and with another hop's key, and both are `ErrHMAC`. It also
relabels the packet as another version and processes it under parameters
that name that version with the same key, which is `ErrHMAC` because the
version byte is under the HMAC. A private key from another scheme is not a
forgery but a caller error, and `Process` returns `kem.ErrKeyType` for it.
Only `kem.ErrCiphertext` is folded into `ErrHMAC`.

**The KEM requirement.** The `kem.Scheme` contract asks for IND-CCA2. The
reason is concrete: a hop decapsulates whatever ciphertext it is sent and
reveals through accept or reject whether the derived HMAC key was right. That
is a decapsulation oracle of a limited kind. ML-KEM is designed for it. For
the [DHKEM](../schemes/dhkem.md) adapter the claim is unproven here.

**Link unlinkability.** The outgoing packet's ciphertext was encapsulated
independently of the incoming one, and until the hop decrypts, it sits inside
the routing info under that hop's keystream. The outgoing routing info is the
incoming one with a layer of ChaCha20 removed and shifted. The outgoing HMAC
was likewise inside the encrypted frame. `TestForwardedPacketsShareNothing`
checks that no 16-byte window survives at the same or the shifted offset.
That test would catch a bug that forwarded bytes in the clear. It is not
evidence of indistinguishability.

**Route-length hiding.** The packet has the same length at every hop. Unused
space starts as random bytes ([filler](filler.md)), and
`TestPaddingIsRandom` checks that what the final hop of a one-hop route sees
after its frame differs between two senders' random sources and is not all
zero. That rules out a constant. It is not a test of indistinguishability.
The final hop learns it is final. As in BOLT 4, a hop may infer bounds from the size of its own
frame relative to R. Whether the conditional `next_ciphertext`, which makes
the final frame C bytes shorter than a forwarding frame, leaks anything
beyond "I am final" has not been analyzed.

On the failure path, `DecryptError` strips one layer per route hop, so the
time it takes at the sender reveals the route length. BOLT 4 recommends a
fixed 27 iterations to hide that, which is not implemented. See
[failure messages](failure-messages.md).

**Failure attribution.** `TestFailureMatchesBOLT4` reproduces BOLT 4's
"Returning Errors" vector byte for byte, with its attribution data left
out. `TestMalformedFailureIsAttributed` checks that a hop whose HMAC
verifies over a failure with an overrunning length field is still named,
alongside `ErrFailureSize`. `attribution_data` is not implemented.

**Post-quantum security.** The symmetric parts are ChaCha20 with 256-bit keys
and HMAC-SHA256. The public-key part is whatever KEM is plugged in. With
[ML-KEM](../schemes/ml-kem.md) alone the format has no classical-only
component. With a [DHKEM](../schemes/dhkem.md) alone it has no post-quantum
security at all; those schemes exist only as halves of hybrids.

**Hybrid robustness.** See [hybrid KEMs](hybrid-kems.md). The combiner is
the general split-key PRF form of Giacon, Heuer and Poettering, the paper
Stainton cites. It is not a byte-for-byte copy of Stainton's Algorithm 16.
The robustness claim is that paper's theorem as Stainton summarizes it; the
paper has not been ingested here, and the instantiation with HMAC-SHA256
has not been reviewed.

## Known gaps

No constant-time analysis has been done, and that includes the lattice code
in `kem/lattice.go` that the Kaiburr sets use. The secp256k1, secp384k1 and secp512k1
Diffie-Hellman KEMs are not constant time: the secp384k1 scalar
multiplication is documented as variable time, the secp512k1 one makes no
constant-time claim, and the secp256k1 one calls a
library ECDH routine that makes no constant-time claim. The P-521 one runs on
the standard library's `crypto/ecdh`, whose backend states that it is
constant time; that is a claim read in the source, not measured. See [DHKEM](../schemes/dhkem.md).

One KEM key shared with the transport handshake is not a case to analyze:
the owner ruled on 2026-12-21 that the onion and transport keys are separate.

Denial of service has not been studied. Each incoming packet costs a
decapsulation before the HMAC can reject it. For ML-KEM that is cheap. The
[Kaiburr](../schemes/kaiburr.md) paper reports decapsulation at roughly 2.5
times ML-KEM-1024's cycle count for its smallest set and about 20 times for
its largest, on one Intel microarchitecture.

Everything else undecided is in [open questions](../open-questions.md).
