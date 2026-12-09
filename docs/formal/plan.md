# Formal verification plan

Status, 2026-12-09: steps 1 to 3 are done and on `main`.
P1, P2 and P3 are proven in Lean over a hand-written model of the
byte-level algorithm; see [the Lean model](lean/README.md). P4, P5, P8 and
P10 are checked in ProVerif over a symbolic model with ideal primitives;
see [the ProVerif model](proverif/README.md). Layer unlinkability and tail
indistinguishability are checked as ProVerif equivalences; see
[unlinkability](proverif/unlinkability.md). Of step 4, P9 is machine
checked for classical adversaries in [EasyCrypt](easycrypt/README.md) and in
[Lean over VCV-io](vcvio/README.md); the reduction for P5 and P6 is plan
only, as is step 5. Parts of the Go code are proven against the Lean model
with Goose and Perennial; see [the Goose project](goose/README.md).
Since the second round of work on 2026-12-08: `Process` is proven against
the model's `peel` under named contracts; the failure path is modelled in
Lean with attribution proven (P10 over a model); EasyCrypt carries P9 to
many challenges under one key and bounds integrity and payload secrecy for
one honest hop; and route blinding (ADR-005) is modelled in
[ProVerif](proverif/blinding/README.md).
A one-page summary across this repository and its siblings is in
[the wiki](../wiki/formal-verification.md).
None of these results is a proof that the scheme is secure. Lean 4,
ProVerif, Tamarin, EasyCrypt and TLC are installed on the development
machine; `docs/execution.md` section 7 says where and how to run each.
CryptoVerif is not installed.

This document says which properties of the [KEM Sphinx
specification](../spec/pq-onion-routing.md) are worth proving, which tool
fits each, and in what order to do the work. The starting point is that
there is nothing to inherit: section 6 of Stainton's paper is a placeholder
and its Verifpal, ProVerif and Tamarin appendix headings are empty.

## What "secure" has to mean

The properties, in the order a reviewer would ask about them.

| # | Property | Statement |
|---|---|---|
| P1 | Correctness | A packet built for a route delivers each hop its payload, and only the final hop sees a zero `next_hmac`. |
| P2 | Filler correctness | The tail the final hop receives equals the filler the origin node computed, for every combination of frame lengths that fits. |
| P3 | Parser safety | `Process` never reads outside the routing block and accepts no frame that extends past it. |
| P4 | Integrity | A hop accepts a packet only if an origin node built that exact header for that hop and that associated data. |
| P5 | Payload secrecy | A hop's payload is secret from everyone but the origin node and that hop. |
| P6 | Unlinkability | An adversary who sees a packet enter and leave an honest hop, among other traffic, cannot tell which output matches which input. |
| P7 | Route-length hiding | No hop learns its position or the route's length beyond what its payload says. |
| P8 | Replay safety | With the replay log, an honest hop forwards at most one packet per `(key, ciphertext)`. |
| P9 | Hybrid robustness | The hybrid KEM is IND-CCA2 if either half is. |
| P10 | Failure attribution | A failure message the origin node accepts was produced by the hop it is attributed to. |
| P11 | Bounded path | No one, even knowing every private key, can build a packet that more than a fixed number of honest hops in a row will accept. |
| P12 | Wrap resistance | Given a packet, no one who lacks the shared secret of the hop that produced it can build a packet that some hop, under a key of the attacker's choosing, would process into it. |

P1 to P3 are functional and have exact answers. P4 to P12 are cryptographic
and are statements about adversaries. P6, P7, P11 and P12 are this
document's names for the properties the onion-routing literature defines;
the next section gives those definitions and the mapping.

## The security model this has to meet

The models in step 2 and step 3 below are only worth writing if their
queries say what the onion-routing literature means by secure. This section
records that meaning, where it comes from, and where this format differs
from the format it was defined for.

How each source was read: the Sphinx paper (Danezis and Goldberg, IEEE S&P
2009) was read in full for sections 2 to 4. Kuhn, Beck and Strufe, "Breaking
and (Partially) Fixing Provably Secure Onion Routing" (IEEE S&P 2020) was
read as arXiv 1910.13772v1 through its main body; its Appendix E, the proof
for the repaired Sphinx variant, was not read as text and what is said about
it below is second-hand. Camenisch and Lysyanskaya, "A Formal Treatment of
Onion Routing" (CRYPTO 2005) was not read; its definitions are taken as the
other two papers restate them. For Kuhn, Hofheinz, Rupp and Strufe, "Onion
Routing with Replies" (ASIACRYPT 2021) only the abstract was read.

### What Sphinx proves, and from what

**Threat model (section 2.1).** The adversary observes all traffic, can
intercept and inject messages, and controls some but not all of the mixes on
a message's path, including their keys. The format must make it infeasible
to link a message leaving an honest mix to one that entered it, must not let
a corrupt mix learn the path's length or its own position (being first or
last is excluded, since traffic analysis shows that anyway), and must resist
replay and tagging. Flooding, n-1 attacks, and dropping or delaying messages
are declared out of scope as not being problems a packet format can solve.

**Assumptions (section 3.1).** A prime-order group in which decisional
Diffie-Hellman is hard. Five hash functions modelled as random oracles: the
key derivations for the MAC, the stream and the payload cipher, the replay
tag, and the blinding factor. A MAC that is a PRF, a stream generator that
is a PRG, and a payload cipher that is a pseudo-random permutation over the
whole message body (LIONESS). For the integrity proof alone, the MAC and the
generator are strengthened to random oracles, because there the adversary
knows their keys.

**The four properties (section 4).** Sphinx proves the four properties of
Camenisch and Lysyanskaya, which that paper shows are enough to realize an
ideal onion-routing functionality in the Universal Composability model.

| Property | Statement in Sphinx | What the proof uses |
|---|---|---|
| Correctness (4.1) | Without an adversary, each mix gets the right message and the destination the right payload. | Inspection. |
| Integrity (4.2) | No adversary, even one that knows every private key, can build a message that more than `N = r + 1` honest nodes in a row process successfully, where `r` is the maximum path length. | The MAC and the stream generator as random oracles, and the layout of the header: after enough hops every byte a node authenticates is a XOR of generator outputs the adversary cannot steer. |
| Wrap resistance (4.3) | Given a message, no adversary can produce another that a mix, even one whose key the adversary picks, would process into it. | The blinding hash: the adversary would need `alpha^h(alpha, s)` to hit a given group element. |
| Security (4.4) | The game below. | Decisional Diffie-Hellman, then the MAC, the generator and the payload cipher. |

**The security game (section 4.4).** The adversary names a path and picks
the private key of every node on it except one, the challenge node `N` at
position `j`. It also picks a destination, a message, and whether the
message is a forward message or a reply. It then names a second path,
destination, message and kind, which must agree with the first up to and
including `N` and may differ freely after it, in length too. The challenger
flips a bit, builds the message for the first or the second choice, and
hands it to the adversary. The adversary may submit any message to `N` and
see what `N` does with it, except one whose header equals the challenge
header. It wins by guessing the bit. The proof is two game hops. The first
replaces the shared secret at `N` with a random group element, which is
decisional Diffie-Hellman; the oracle is argued harmless because a header
with the same group element and anything else changed fails the MAC, and
one with a different group element that passes the MAC must have been built
by someone who knew its secret already. The second replaces the routing
block, the MAC and the payload with random strings, which is the PRG, MAC
and permutation assumptions. Because the adversary chose the kind of each
message, the same game gives indistinguishability of forward messages and
replies.

**What Sphinx does not claim.** Nothing about timing, dropping, flooding or
traffic analysis. Nothing about nodes at the edges, which see plaintext.
Payload integrity at intermediate hops: a modified payload is garbled by the
wide-block cipher and detected only at the end.

### What was later found wrong

Kuhn, Beck and Strufe show that the four properties as stated do not imply
the ideal functionality, and that proofs written against them missed real
attacks. Four findings matter here.

The first is a leak in Sphinx itself. The last node decrypts a routing block
whose unused part the sender filled with zeros, with the filler after it. It
can see where the zeros stop, and that position bounds the path length from
below. The fix is to fill the unused part with random bytes.

The second is that the security game ends at the honest node. It says
nothing about a corrupt receiver or exit, so a format can satisfy all four
properties and still tell the receiver the whole path.

The third is that integrity and wrap resistance add nothing to privacy when
combined with the other properties. They are not wrong, but they are not
what an anonymity proof should be built from.

The fourth is about the oracle. Several proofs, Sphinx's among them, let the
adversary query only onions whose header differs from the challenge. That
quietly removes the adversary who changes the payload under an unchanged
header, which is exactly a tagging attack, and Sphinx's payload has no
per-hop integrity.

Their replacement is three properties, shown to imply the ideal
functionality against an adversary who controls links, a fraction of relays
and all receivers, but does not use timing and does not drop or delay.

| Property | Game |
|---|---|
| Onion correctness | The three conditions of correctness, each allowed to fail with negligible probability, since a replay check can reject an honest onion by collision. |
| Layer unlinkability (LU) | The adversary picks a message and a path with an honest node at position `j`. It receives either the first layer of that onion, or the first layer of an onion for a random message on a path that only shares the stretch from the sender to the honest node. In both cases it also receives what the honest node outputs for the real onion. It has a processing oracle at the honest node for everything except the challenge onions. It must say which first layer it got. This is what stops an adversary from bridging an honest node. |
| Tail indistinguishability (TI) | The adversary picks a message and a path with an honest node at `j` and a corrupt receiver. It receives the layer after the honest node, either of the real onion or of an onion for the same message on a random path that only shares the stretch from the honest node to the receiver. Same oracle. It must say which. This is what stops a corrupt receiver, or any node after the honest one, from learning what came before. |

Their Theorem 8 is that a Sphinx variant with per-hop authenticated
encryption of the payload and random padding meets these, for forward
messages only. Original Sphinx cannot, because its payload has no per-hop
integrity. Replies are a separate problem: the 2021 paper builds a new
framework for them and says existing formats do not provably protect reply
payloads.

### How this format differs, and what that does to each proof step

These are arguments, not results. Each is a place where a model has to be
checked, and a place where it could fail.

**The Diffie-Hellman step becomes a KEM step.** Sphinx's first game hop
replaces the secret at the honest node using decisional Diffie-Hellman, and
then needs a separate argument for why the processing oracle does not help.
Here the secret comes from `Decaps`, and the reduction is to IND-CCA2, which
is the reason the specification requires it and not IND-CPA. The oracle
argument does not go away. Queries that carry a different ciphertext are
answered by the KEM's decapsulation oracle. Queries that carry the challenge
ciphertext with other bytes changed cannot be, and need a MAC
unforgeability step under the challenge key, the same shape as Sphinx's
argument. What does disappear is blinding: in Sphinx every hop's group
element is a function of the previous one and the secrets, and the proof
carries that through the hybrids. Here the ciphertexts are independent
encapsulations.

**There is no payload outside the header.** Lightning's per-hop data lives
in the routing block, and the HMAC covers the whole packet. Two consequences.
The tagging attack that the fourth finding describes has nothing to tag: any
change to any byte fails the HMAC at the next honest hop. And the oracle
restriction that was a weakness for Sphinx is not one here, since "header
differs from the challenge" and "packet differs from the challenge" are the
same condition. The oracle's input is the pair of packet and `ad`, and the
model's oracle must be written to accept every pair except the challenge
packet under the challenge `ad`, so that this is a result and not an
assumption. The challenge packet under a different `ad` is a permitted
query, and has to fail the HMAC. This is the current answer to whether dropping the SPRP
payload changes the model: it removes a property Sphinx needed (payload
non-malleability by wide-block garbling) and replaces it with a stronger one
(per-hop integrity of everything), at the price that a format with a
sender-unknown payload, such as a reply block, cannot be built this way.

**Padding is random.** The first finding does not apply as long as the
origin node draws the initial routing block from a random source. The
specification makes that a MUST and `TestPaddingIsRandom` checks the
reference implementation. In a model, TI is the property that would catch a
regression.

**The receiver is the last hop.** Lightning has no separate destination
address inside the packet: the final node is a hop that finds a zero
`next_hmac`. Kuhn and co-authors note that Sphinx was never analysed with
the receiver as the exit and that its payload design fails there. With
whole-packet integrity that particular failure does not arise, but the TI
game should be instantiated with a corrupt final hop, since that is the
normal case for a payment.

**Wrap resistance has a different source.** Sphinx gets it from the blinding
hash, which this format does not have. Here a forwarded packet's routing
block ends with keystream bytes produced under the forwarding hop's `rho`
key. To wrap a given packet, an attacker needs a secret whose stream matches
that tail at the right offset, over at least `33 + C` bytes, which is a
preimage search on the stream generator keyed through HMAC. That needs the
generator modelled as more than a PRG, as in Sphinx's integrity proof.

The property is weaker here than in Sphinx in one respect. A hop's payload
is consumed and not forwarded, so whoever knows hop `i`'s secret (the
origin node, or hop `i`) can keep the ciphertext, change the payload to
other bytes of the same length, recompute the HMAC, and get a different
packet that hop `i` processes into the identical forwarded packet. In
Sphinx everything forwarded depends on the whole input. P12 is therefore
stated for an attacker without that secret, and at hop `i` itself the
replay tag is what rejects the variant, since it carries the same
ciphertext. Since the third finding says wrap resistance is not needed for
privacy, P12 is low priority.

**The path bound is not `max_hops`.** Sphinx's integrity bound is `r + 1`.
Here frames vary in length and the smallest forwarding frame is `33 + C`
bytes, well under the `132 + C` budget, so a sender can legitimately fit
more than `max_hops` hops into `R` by using small payloads. The honest
maximum is `floor((R - 33) / (33 + C)) + 1` hops, and P11's claim is that
nobody exceeds it by more than a constant. What stops a longer path depends
on the KEM. With implicit rejection (ML-KEM) any `C` bytes decapsulate to
some secret, so the only barrier is the 32-byte `next_hmac` having to match
inside bytes that earlier hops' keystreams determine; the proof then rests
on the MAC as a random oracle, as Sphinx's does. With explicit rejection (a
DHKEM) an invalid point is a second barrier.

**No replies, so no forward and reply indistinguishability.** There are no
reply blocks. Failure messages travel back under the same secrets, but they
are a different object with their own property (P10) and are outside all of
the games above. If route blinding or onion messages are added later, the
2021 framework is the one to read first.

**The associated data links hops by design.** Every hop on a route sees the
same `payment_hash`, and it is bound into the HMAC. Two colluding hops link
a payment with no cryptanalysis at all. So the honest statement of P6 for
Lightning is that the packet adds nothing to what `ad`, amounts, expiries
and timing already reveal. In the games, `ad` is an input the adversary
chooses and both worlds share. Hiding the link is a job for a different
`ad` (PTLCs), not for the packet format.

**Out of scope, as in every paper above.** Timing, dropping, delaying and
probing. For Lightning that excludes a great deal of what a real attacker
does, and the documents should not let a proof of LU and TI read as a claim
about payment privacy.

### What the models have to contain

| Model requirement | Because |
|---|---|
| LU and TI as the targets of step 3, stated with `choice` (ProVerif) or diff-equivalence (Tamarin), not as reachability queries | They are distinguishing games. A secrecy query on the payload proves less. |
| One honest hop at each position of a two-hop and a three-hop route, with every other key adversary-chosen, including the final hop's | The games quantify over the honest node's position, and TI is about what follows it. |
| A processing oracle at the honest hop that accepts any packet but the bit-identical challenge, with the replay table in the model | The fourth finding. Restricting the oracle hides tagging. |
| Adversary-chosen `ad`, the same in both worlds | It is public and shared across hops. |
| The KEM as an IND-CCA2 primitive, in two variants (implicit rejection as in ML-KEM, explicit as in a DHKEM), and keys the adversary may generate dishonestly for corrupt hops | The reduction target, and the wrap-resistance and bounded-path adversaries choose keys. |
| The unused routing block as a fresh name per packet | A constant there is the path-length leak, and the model should be able to show the attack when it is changed to a constant. |
| A deliberately broken variant for each property (zero padding; HMAC that skips `routing_info` or `ad`; no replay table) that the tool finds an attack on | A model that proves everything may be too abstract. Finding the known attacks is the check that it is not. |

The symbolic limit stated below still holds: a ProVerif model that treats
the routing block as a list of terms proves LU and TI for that abstraction.
The byte-level facts it assumes, that shifting and the filler make the
forwarded block equal what the origin node authenticated, are P1 and P2 and
belong to Lean.

## Which tool for which property

Each tool family answers a different kind of question, and using the wrong
one produces a proof of something nobody asked.

| Tool | Model | Good for here | Not for |
|---|---|---|---|
| Lean 4 | Functional program plus theorems | P1, P2, P3 over the real byte-level algorithm, for all route lengths and frame sizes | Adversaries, unless a game-based library is built first |
| ProVerif / Tamarin | Symbolic (Dolev-Yao), unbounded sessions | P4, P5, P8, P10 as trace properties; P6 as observational equivalence for a fixed, small route | Anything that depends on bit lengths, XOR algebra, or the filler |
| CryptoVerif / EasyCrypt | Computational, game-based | P9, and a reduction of P5 and P6 to IND-CCA2 plus PRF and PRG assumptions | Fast iteration; these are the expensive proofs |
| TLA+ / PlusCal, or P | State machines, model checked | P8 with crash and restart of the replay log; the HTLC forwarding state machine around the onion | The cryptography itself |

Two limits are worth stating before any work starts.

A symbolic model treats ChaCha20 and XOR as a perfect black box or as an
equational theory the tools handle poorly. The filler and the shifting of
the routing block, which are the parts of Sphinx that have had real bugs,
are invisible at that level. That is why P2 belongs in Lean and not in
ProVerif.

"Post-quantum secure" is not something ProVerif or Tamarin proves. Symbolic
proofs assume the primitives are ideal. The quantum question lives in the
assumption (ML-KEM is IND-CCA2 against a quantum adversary) and in whether
the reduction survives in the quantum random oracle model. Only the
computational track speaks to that, and for the hybrid combiner the QROM
status of the split-key PRF construction has to be checked against the
literature, not assumed.

## Work, in order

### 1. Lean: the packet algebra (P1, P2, P3)

This is first because it is self-contained, the tool is installed, and it
targets the part of the design this project changed: variable frame lengths
with a conditional ciphertext field.

Model a keystream as an arbitrary function `Nat -> Byte` per hop, so the
theorems hold for any stream cipher. Define `wrap` (step 5 of packet
construction), `peel` (steps 5 to 8 of decryption) and `filler` over
`List Byte` or `ByteArray`. Prove:

- `peel (wrap ...)` returns the hop's payload and the packet `wrap` produced
  for the rest of the route (P1).
- After `n-1` peels the tail equals `filler` (P2).
- `peel` on arbitrary input either fails or returns slices within bounds
  (P3).

The HMAC is a parameter here; the theorems are about bytes lining up.

The secp384k1 repository already extracts Lean definitions from Go limb
code with a generator and proves properties of the extracted model. The
same approach applies to `generateFiller` and the forwarding branch of
`Process`, and would connect the proof to the code and not only to a
transcription of it. Start with a hand-written model and decide on
extraction once the theorems are stable.

Exit: `lake build` passes with no `sorry`, and the model's output matches
`testdata/vectors.json` for a keystream instantiated from the vectors.

**Result (2026-12-05).** Done, hand-written. The model and its proofs are in
[lean/](lean/README.md), and `make lean` builds them. P1, P2 and P3 are
proven with no `sorry`, the length prefix is abstracted behind a codec law
that the BigSize codec is proven to satisfy, and the model reproduces every
packet of all three routes in `testdata/vectors.json` with the HMAC taken as
recorded and the padding recovered from the final hop. Two things came out
of it. P1 needs the tag of each packet the wrap builds, after the first hop's, to
be nonzero, because a zero `next_hmac` ends the route; the probability is
about `2^-256` per forwarding hop, and it is now a stated hypothesis. And P2 needs nothing of the parser: it is a fact
about keystreams and frame lengths alone.

**A route to the Go code itself.** Perennial
(<https://github.com/mit-pdos/perennial>) now runs on Lean 4 over
iris-lean, and its goose tool translates Go source into a Lean model. That
would let P1 to P3 be proved of `generateFiller` and `Process` as written,
replacing the question of whether to extract or hand-write this model: the
hand-written `filler` and `peel` become the specifications that Hoare
triples for the translated functions are stated against. The model is
written as plain functions over `List UInt8` and pinned to v4.36.0, the
toolchain Perennial's `lean-toolchain` names, with that in mind. When this
was written, on 2026-12-05, nothing had been tried; the result is below.
Perennial's README also says it has a crash semantics and a
crash adequacy theorem but no crash program logic yet, which bears on step 5
and the replay log under crashes. All of this is as read from the README on
2026-12-05, not tested.

**Result (2026-12-08).** The route works. [goose/](goose/README.md) proves
the BigSize codec, `frameSize`, `xorBytes`, `generateFiller` and `Process`
of the Go code against the model's definitions, `Process` against `peel` on
every path. `Process` holds under six contracts for the untranslated
primitives and the KEM interface, a hypothesis that `==` on a 32-byte array
is equality, and two hypotheses on the parameters. One of those, that the
routing info plus the ciphertext stays below `2^62`, exists because
`Params.Validate` did not bound it when the proof was written
([issue 11](https://github.com/Roasbeef/pq-sphinx/issues/11)). The Go code
was fixed on 2026-12-09; the hypothesis stays until `Validate` is
translated. The
`NewPacket` triple is stated and not proved.

The failure path is modelled in the same library: `lean/PqSphinx/Failure.lean`
proves the round trip of a failure message and what the origin can be made
to conclude under corruption, and the model is checked against
`DecryptError` on 32 generated cases. See
[the failure message](lean/README.md#the-failure-message).

### 2. ProVerif: the header as a protocol (P4, P5, P8, P10)

Model the KEM as `decaps(sk, encaps(pk(sk), r)) = ss(pk(sk), r)`, with
implicit and with explicit rejection, the HMAC and stream cipher as constructors, and a
bounded route (one, two and three hops, with each position in turn
compromised). The requirements table in the security-model section applies
from the first model on, so that step 3 extends this model and does not
replace it. Queries:

- Secrecy of each honest hop's payload (P5).
- Correspondence: an honest hop's accept event implies a matching origin
  event with the same payload, associated data and successor (P4).
- Injective correspondence with the replay table, for P8.
- Correspondence for failure messages (P10).

Tamarin is an alternative if the replay table or the XOR in the failure
path needs its multiset rewriting and built-in XOR theory. Pick one after
the first hop model works; do not maintain both.

Exit: every query proved or a documented attack trace, with the model in
`formal/proverif/` and a CI job that runs it.

**Result (2026-12-05).** Done in ProVerif 2.05; the model is in
[proverif/](proverif/README.md) and `make proverif` runs it. With one
honest hop, routes of one to three hops, and an adversary who holds every
other key and picks the associated data, every query for P4, P5, P8 and P10
comes out true, for a KEM with implicit rejection and for one with explicit
rejection. Four deliberately broken variants (the HMAC without `ad`, the
HMAC without the routing info, no replay log, a failure tag not keyed from
the secret) each make ProVerif report the matching property false. No query
found a problem with the format. There is no CI job, because the repository
has no CI; the make target is the gate.

An independent review found one more gap of the same kind as the routing
info one, which the model cannot close: taking the ciphertext out of the
HMAC changes no result, because the symbolic KEM already ties one ciphertext
to one secret. The version is likewise untested, with one version in the
model. So the model checks that `ad` and the routing info have to be under
the HMAC, and is silent on the other two fields.

Four things to carry into step 3. The replay log is in the model as an
assumption (a tag is recorded by at most one run of the hop), so P8 here
says the forward is guarded by the log and the tag is a function of the
secret, and no more. The stream cipher needed explicit malleability rules
before the variant without the routing info under the HMAC was caught; with
encryption as an opaque term that variant passed. Those rules cover
replacing a field whose contents the adversary knows, one layer deep; a
rule for flipping bits of an unknown field made ProVerif not terminate, and
that is the tagging adversary step 3 cares about, so step 3 has to find
another way to express it or move to Tamarin. And two broken variants meant
for P5 (a KEM that leaks its secret, a public stream key) did not terminate
either, so P5 has only a sanity query in place of a broken variant.

ProVerif was enough for the trace properties, including the replay table,
so Tamarin was not needed for this step. The choice for step 3 is still
open, for the reason above.

### 3. ProVerif or Tamarin: unlinkability (P6, P7)

The targets are layer unlinkability and tail indistinguishability as
defined in the security-model section, each stated as an equivalence between
the two worlds of its game, with the processing oracle present. These
queries are much harder to get through than trace properties. Expect to
restrict to one honest hop and routes of two and three hops. P7 follows from
TI with a corrupt final hop plus the fixed packet length. Each broken
variant in the requirements table is run first: the tool has to find the
path-length attack on zero padding before a proof of TI on random padding
means anything.

This step is where the symbolic model of the routing block has to be chosen
with care, because a model that is too abstract proves unlinkability
trivially.

Done on 2026-12-05, in [proverif/unlinkability.md](proverif/unlinkability.md)
and [tamarin/README.md](tamarin/README.md). What was run, on ProVerif 2.05
and Tamarin 1.12.0: five LU games and three TI games, on routes of two and
three hops with one honest hop at every position, each as a `choice`
equivalence. With the format as specified all eight come out true under an
implicit-rejection KEM, an explicit-rejection KEM and a KEM that does not
bind its ciphertext. Each broken variant fails a game it should: zero
padding fails all three TI games, an HMAC without the routing info, without
the associated data or without the ciphertext fails LU, no replay log fails
LU and TI, and a KEM whose ciphertext leaks the secret fails everything.
The tagging adversary, which ProVerif could not express, is a small Tamarin
model with XOR built in: with the specified HMAC a blind bit flip of a
forwarded field is proved impossible, and with the routing info left out of
the HMAC Tamarin finds it.

What this does not show. The routing info is four slots with one frame per
slot, so frame lengths, BigSize and bit-level changes inside the
equivalences are outside the model. There is one challenge and one honest
hop in each game, and routes stop at three hops. For the three HMAC variants
the TI games end with "cannot be proved" and no trace, which says nothing
either way; LU catches all three. The Tamarin model needs two restrictions
to terminate (one packet from the origin node, and the honest hop only
processes secrets the origin node encapsulated), and a richer version with
the full frame did not finish. As everywhere in this plan, the result is
about an abstraction with ideal primitives and is not a proof that the
scheme is secure.

### 4. Computational: the combiner and the reduction (P9, then P5, P6)

P9 first. The claim is from Giacon, Heuer and Poettering and the proof is
on paper; mechanizing it in EasyCrypt or CryptoVerif is a bounded task and
checks the specific instantiation here (HMAC-SHA256 keyed by each half's
secret, labels with an index byte, both ciphertexts as input).

The functional half of P9 is done in Lean as of 2026-12-08: `hybrid` in
`lean/PqSphinx/Kem.lean` takes two `KEM` values and a combiner and returns
a `KEM`, and `hybridCorrect` proves the result perfectly correct when both
halves are, for any combiner. That says decapsulation recovers the secret.
It says nothing about IND-CCA2. Staying in Lean for the security half would
mean a game-based library. VCV-io (ePrint 2026/899) is the candidate found
on 2026-12-08: oracle computations, a relational program logic and
game-hopping tactics on Lean 4 with Mathlib. The packet library has no
dependencies, so the VCV-io work is a separate lake project.

The security half of P9 is done as of 2026-12-08 for classical adversaries,
twice. `easycrypt/` proves `hybrid_cca_first` and `hybrid_cca_second`, with
`_delta` forms that replace perfect correctness of the secure half by twice
its decapsulation failure probability; that is the form ML-KEM needs.
`vcvio/` proves `hybrid_ind_cca_left` and `hybrid_ind_cca_right` over
VCV-io's definitions, with the same bound. Both reduce to the secure half's
IND-CCA advantage and the PRF advantage of the keyed function, with no
random oracle and no split-key PRF notion. What remains of P9: the game has
one key pair and one challenge, and a node key receives many encapsulations,
so the packet format needs a multi-challenge notion or a hybrid argument;
the Diffie-Hellman KEM's own IND-CCA security is assumed; and nothing
covers a quantum adversary. Since neither proof uses a random oracle, that
last question is about HMAC-SHA256 as a PRF against a quantum adversary
making classical queries, which is argued in the EasyCrypt README and not
checked. The paper could not be fetched and its proof was not compared.

**Second round (2026-12-08).** Two more pieces are proven in EasyCrypt; see
[easycrypt/](easycrypt/README.md). `mc_from_single` shows, for any KEM,
that the advantage against `q` challenges under one key pair equals `q`
times one reduction's single-challenge advantage, and `hybrid_mc_first`,
`hybrid_mc_second` and their `_delta` forms apply it to the hybrid. The
game hands the adversary all `q` challenges at once; the adaptive game,
where challenges arrive between decapsulation queries, is not proven. The
`_delta` forms need both encapsulation distributions lossless, which the Go
DHKEM's `Encapsulate` is not. There is still no multi-user notion. The
second piece is a first step toward P4 and P5: for one hop and one honest
packet, `hop_integrity` and `hop_secrecy` bound integrity and payload
secrecy by the advantages against the KEM, the key derivation as a PRF, the
MAC and the stream as a PRG, with hybrid instances in `HopHybrid.ec`. The
key derivation assumption is HMAC keyed through its message input, which
differs from the combiner's assumption of HMAC keyed through its key input.
The hop model has one hop, one honest packet, no replay log and no
unlinkability, so it is not the reduction for P5 and P6 described below.

The Kaiburr authors proved their decryption-failure bounds in EasyCrypt,
adapting an existing framework for ML-KEM. If Kaiburr becomes a suite, that
is the ecosystem to stay compatible with.

A Lean library, `PqKaiburr`, under `lean/PqKaiburr/` (see
[its README](lean/PqKaiburr/README.md)), models the field arithmetic,
compression, noise samplers and bit packing of `kem/lattice.go` and proves
each equal to its formula, including the overflow facts and the Kaiburr
noise distribution. It does not prove the inverse NTT or ring
multiplication, the model is transcribed by hand and not extracted from the
Go, and these are functional properties of the arithmetic, not security. It
is separate from the EasyCrypt work above, which concerns the failure bound.

A full computational proof of P5 and P6, in the style of the original
Sphinx paper's reduction and the later corrections to it, is the largest
item on this list and is a research result in its own right. It should be
scoped as a paper, not as a task.

### 5. TLA+ or P: the node around the packet (P8 with failures)

The onion is processed inside an HTLC state machine with persistence. The
questions here are operational: is a replay tag durable before the HTLC is
forwarded, what happens on a crash between the two, and can pruning by
expiry ever re-admit a live packet. This step waits for an integration
target.

## What testing already covers

P1, P2 and P3 are proven in Lean over the model (step 1); the tests below
check the Go code, which the model transcribes by hand. P4, P5, P8 and P10
are checked symbolically in ProVerif (step 2), over an abstraction that is
further from the Go code than the Lean model is. For the code itself, and
for the rest, the evidence is tests. `TestRandomRoutes` checks P1
and P2 on random frame lengths, `TestMalformedFrames`, `TestSmallRoutingInfo`,
`FuzzProcess` and `FuzzFrame` check P3, `TestTamperingIsDetected` checks
single-bit cases of P4, `TestPaddingIsRandom` checks the precondition of P7
that the first finding above is about, `TestRouterRejectsReplay` checks P8
without crashes, `TestHybridNeedsBothHalves` checks a necessary condition of
P9, and `TestFailureRoundTrip`, `TestMalformedFailureIsAttributed` and
`TestFailureMatchesBOLT4` check the honest case of P10. Nothing tests P11 or
P12. None of these says anything about an adversary.

## Open questions

- Can goose translate `generateFiller` and `Process`, and can Perennial
  prove them against the step 1 model? That would replace the question of
  extracting the model from the Go code. Step 1 wrote it by hand, so a change
  to `packet.go` or `process.go` can leave it stale, and only the vector
  check would notice. Answered for `generateFiller` and `Process` on
  2026-12-08, under named contracts; see [goose/](goose/README.md).
  `NewPacket` is stated and not proven.
- Is the split-key PRF combiner with HMAC proven in the QROM, or only
  classically? If only classically, is an X-Wing-style hash combiner the
  better choice?
- Does removing the SPRP payload change the security model compared with
  the Sphinx proofs, given that Lightning's payloads sit in the header? The
  security-model section argues that it replaces payload non-malleability
  with whole-packet integrity and removes the tagging attack. Step 3 has since
  checked layer unlinkability as a symbolic equivalence, with the oracle
  answering every packet but the challenge, and the Tamarin model checks the
  tagging attack with XOR; both are over ideal primitives and bounded routes,
  with the limits in [unlinkability](proverif/unlinkability.md). The
  computational form of the claim is not proven.
- By how much can an adversary exceed the honest path bound in P11?
- Appendix E of Kuhn, Beck and Strufe (the proof for the repaired Sphinx
  variant) and the Camenisch and Lysyanskaya paper still need a first-hand
  read before step 4 is scoped.
