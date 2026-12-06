# ProVerif models of unlinkability

Step 3 of the [formal plan](../plan.md): layer unlinkability (LU) and tail
indistinguishability (TI), the two games of Kuhn, Beck and Strufe that the
plan's security-model section adopts for P6 and P7, stated as equivalences
between the two worlds of each game. Also here are three smaller pieces of
step 2 that were left open: a route through two honest hops, a KEM that does
not bind its ciphertext, and a broken variant for payload secrecy (P5) that
terminates.

A result here is a statement about an abstraction in which the KEM, the
HMAC and the stream cipher are ideal and messages are terms, not bytes. It
is not a proof that the scheme is secure, it says nothing about a quantum
adversary, and it says nothing about timing, which every game here leaves
out.

## Running

```bash
docs/formal/proverif/run-step3.sh
```

It runs 77 ProVerif jobs, three at a time, and compares each one's results
with the file of the same name in `expected/step3/`. It took eight and a
half minutes on the development machine and needs ProVerif 2.05; see
[execution.md](../../execution.md), section 7. Neither `make check` nor
`make proverif` runs it. `run-step3.sh --update` rewrites the expected
files.

## Files

| File | Contents |
|---|---|
| `equiv-prims.pvl` | Types, key derivation, the MAC, the routing info as four slots and the stream cipher on one slot, the frame, the replay log's channel. |
| `equiv-spec.pvl` | The packet HMAC, the padding and the replay log as specified. |
| `equiv-broken-*.pvl` | The same with one thing broken on purpose. |
| `kem-malleable.pvl` | A KEM that lets anyone make a second ciphertext for the same secret. |
| `kem-leaky.pvl` | A KEM whose ciphertext reveals the secret. |
| `equiv-hop.pvl` | The construction of the routing info, and the honest hop, which is also the game's processing oracle. |
| `lu21.pv` to `lu33.pv`, `ti21.pv` to `ti32.pv` | The games. `lu32` is layer unlinkability on a route of three hops with the honest hop second. |
| `gen-games.py` | Writes the eight game files from one template. |
| `two-honest.pv` | The step 2 trace model with two honest hops. |
| `broken-mac-no-ct.pvl` | A step 2 protocol library whose HMAC leaves out the ciphertext. |
| `run-step3.sh`, `expected/step3/` | The runner and the results it checks against. |

An equivalence run loads `equiv-prims.pvl`, one KEM library, one protocol
library and `equiv-hop.pvl`, in that order, before a game. A trace run loads
`prims.pvl`, a KEM library and a protocol library before `two-honest.pv` or
`sphinx.pv`, as `run.sh` does.

## The games

In every game there is one honest hop H with one long-term key, an honest
origin node, and an adversary who controls the network, supplies the
secret key of every other hop (the final hop's included), picks every
payload, and picks the associated data, which is the same in both worlds.
Routes are two and three hops long, with H at each position.

**Layer unlinkability.** In the left world the adversary is given the first
layer of the real onion. In the right world it is given the first layer of
another onion that follows the same route up to H, ends there, and carries
a fresh name as H's payload. In both worlds, when the onion reaches H, the
adversary gets back the packet H forwards in the real onion. If the two
worlds are indistinguishable, nothing in the bytes of a packet entering H
ties it to the packet leaving H. When H is the last hop (`lu22`, `lu33`)
there is nothing forwarded, and the game says the adversary cannot tell H's
payload from a fresh name, which is payload secrecy (P5) as an equivalence.

**Tail indistinguishability.** Both worlds give the adversary the first
layer of the real onion. When it reaches H, the left world answers with the
packet H really forwards, and the right world with the first layer of a
fresh onion for the rest of the route, H's successor to the final hop, with
the same payloads. If the two are indistinguishable, the hops after H,
including a corrupt final hop, learn nothing about the route before H,
including its length.

**The oracle.** H is a single replicated process that takes any packet
under any associated data. It is both the honest hop of the protocol and the
processing oracle the games require. The game's substitution happens inside
it: the first packet that decapsulates to the challenge's secret and passes
the HMAC takes the challenge's entry in the replay log, and if that packet
is bit for bit the challenge under the challenge's associated data, H
outputs what the game says; otherwise H processes it as it would any other.
So the oracle answers everything except the challenge, including the
challenge under other associated data and every modification of it, and the
exclusion of the challenge itself is done by the replay log, as it is in
the format, not by a rule of the game. Packets under any other secret get
no replay check at all, which gives the adversary more answers than a real
hop would.

## What is modelled, and what is abstracted

**The routing info is four slots.** Step 2 models the routing info as one
encrypted term. That cannot express the leak TI exists to catch: with zero
padding, the final hop sees zeros where a shorter route would have put
filler, and a model with no filler has nothing for the zeros to be next to.
Here the routing info is a tuple of four slots, and each frame fills one.
Each slot is encrypted on its own under the hop's key and the slot's
position. A hop decrypts all four, drops the first, shifts the rest up, and
appends one slot of its own keystream, which is decryption of `zero` at
position five. The origin node computes that keystream for every hop before
the last and writes it into the final hop's routing info as filler, as
"Packet construction" step 5.4 does. Two equations, `dec(k, p, enc(k, p, m))
= m` and `enc(k, p, dec(k, p, m)) = m`, are what make the filler line up;
the second is the stream cipher being its own inverse. This was not checked
against the step 2 abstraction by running it; the claim that the opaque
routing info would miss the zero-padding attack is an argument.

What that costs. Every frame is the same length, so a route of `n` hops
always leaves `4 - n` slots of padding, and the models cannot say anything
about frames of different lengths, the BigSize prefix, or where in a slot a
field sits; those are the [Lean model](../lean/README.md)'s subject. A slot
is opaque: the adversary can replace any slot with any term it can build,
including one built from the slot it replaced, but it cannot XOR a chosen
difference into a slot and have the decryption change by that difference.
The [Tamarin model](../tamarin/README.md) has that operation, for a trace
property.

**The KEM.** `kem-implicit.pvl` and `kem-explicit.pvl` from step 2, and two
more. `kem-malleable.pvl` lets anyone turn a ciphertext into a second one,
`maul(ct)`, that decapsulates to the same secret, which the specification's
KEM requirements rule out; it exists to test the HMAC's coverage of the
ciphertext. `kem-leaky.pvl` lets anyone read the secret from a ciphertext,
and is the broken variant for P5.

**One challenge.** Each game builds one challenge onion, with no other
honest traffic. The honest hop's key appears only at its own position,
since every other key is made from a secret key the adversary supplies.

**The replay log is one message on a private channel.** The challenge's
entry is a message `fresh0` on a private channel, taken by the first run of
H that needs it. ProVerif's translation into Horn clauses may let a message
on a private channel be received more than once. That can only add
behaviours, so an equivalence ProVerif proves still holds, but it makes
ProVerif report some broken variants as "cannot be proved" with no trace,
for an attack that needs the entry twice. Those results are listed as
inconclusive below.

**How to read a result.** ProVerif proves diff-equivalence, which implies
observational equivalence and is stronger. "Observational equivalence is
true" is a proof for the model. "Cannot be proved" with "A trace has been
found" means ProVerif built an execution in which one world takes a branch
the other does not. One trace of each broken variant was read (the games
named below) and each is an attack; the others were not read one by
one. "Cannot be proved" without a trace says nothing either
way.

## Results

Every entry is what ProVerif 2.05 reported on 2026-12-05, as held in
`expected/step3/`. "true" is "Observational equivalence is true". "trace"
is "cannot be proved" with a trace found. "no trace" is "cannot be proved"
without one.

| Variant | KEM | lu21 | lu22 | lu31 | lu32 | lu33 | ti21 | ti31 | ti32 |
|---|---|---|---|---|---|---|---|---|---|
| as specified | implicit | true | true | true | true | true | true | true | true |
| as specified | explicit | true | true | true | true | true | true | true | true |
| as specified | malleable | true | true | true | true | true | true | true | true |
| zero padding | implicit | true | true | true | true | true | trace | trace | trace |
| HMAC without routing info | implicit | trace | true | trace | trace | true | no trace | no trace | no trace |
| HMAC without `ad` | implicit | trace | true | trace | trace | true | no trace | no trace | no trace |
| HMAC without ciphertext | malleable | trace | true | trace | trace | true | no trace | no trace | no trace |
| no replay log | implicit | trace | true | trace | trace | true | trace | trace | trace |
| as specified | leaky | trace | trace | trace | trace | trace | trace | trace | trace |

**The design as specified.** Every game is proved, with the implicit, the
explicit and the malleable KEM. With the abstraction above, a
packet entering the honest hop is not linked to the packet leaving it by
anything in its bytes, the hops after it learn nothing about the route
before it, and the payload addressed to it is hidden, at every position of
two- and three-hop routes. The malleable KEM changes nothing as long as the
ciphertext is under the HMAC.

## Broken variants

The design's results mean something only because each of these comes out
differently. For each, the trace of the game named was read, and only
that one.

**Zero padding** (`equiv-broken-zero-pad.pvl`). TI fails at every position,
which is the path-length leak of Kuhn, Beck and Strufe. In `ti21` the
adversary, holding the final hop's key, tests whether the last slot of the
packet it was given is `zero` encrypted at that position: in the right
world, a one-hop route, that slot is padding and the test succeeds; in the
left world, a two-hop route, it is the filler H appended and the test
fails. LU still holds, as it should, since the zeros sit behind the honest
hop's layer until H removes it. This is the check the plan asks for before
a proof of TI means anything.

**HMAC without the routing info** (`equiv-broken-mac-no-ri.pvl`). LU fails
wherever H forwards. The `lu21` trace is a tagging attack: the adversary
replaces slots two to four of the challenge, whose contents it does not
know, and submits the result. H accepts it, the packet is not bit for bit
the challenge, so H processes it for real, and in the left world it forwards
while in the right world, where H is the final hop, it does not. This is the
tagging adversary of step 2's open question, expressed by slot replacement;
see what the slots cost above.

**HMAC without `ad`** (`equiv-broken-mac-no-ad.pvl`). The same shape in
`lu21`: the adversary submits the challenge under different associated data,
H accepts, and the real processing tells the worlds apart.

**HMAC without the ciphertext** (`equiv-broken-mac-no-ct.pvl` with
`kem-malleable.pvl`). The same shape again in `lu21`: the adversary submits
the challenge with `maul(ct)` in place of `ct`. This is the result step 2
could not get. With a KEM that binds a ciphertext to a secret, leaving the
ciphertext out of the HMAC changes nothing, in step 2 or here. With a KEM
that does not, the trace properties of step 2 still hold (see below), and LU
fails. So the ciphertext has to be under the HMAC for LU unless the KEM is
known to bind, and the specification asks for both.

**No replay log** (`equiv-broken-no-replay.pvl`). LU and TI fail wherever H
forwards. In the `lu21` and `lu31` traces the adversary submits the
challenge twice. The first copy gets the game's substitution; the second is
processed for real, which in the right world finds H to be the final hop and
forwards nothing, while the left world forwards. The TI traces were not
read; the same double submission would work there, since the second copy is
forwarded as the real successor in both worlds, which equals what the first
copy produced in the left world and not in the right. This is the replay
attack the specification's "Replay protection" names.

**A KEM that leaks the secret** (`kem-leaky.pvl`). Every game fails. In
`lu22` and `lu33` this is the broken variant for P5 that step 2 could not
run: the adversary reads H's payload and compares it with the one it
chose. It terminates here in a few seconds where the same idea did not
terminate in step 2's trace model.

**Inconclusive.** The three HMAC variants come out "cannot be proved" with
no trace in TI. The attack that breaks LU does not break TI: in TI both
worlds hold the same challenge, so processing a modified challenge for real
gives the same answer in both, and it uses up the replay log's entry, after
which the substitution never happens. ProVerif's abstraction lets the entry
be used twice, which would let the adversary get both the real answer and
the substitution and compare them. That is the likely reason, argued and
not checked. The design's TI results are unaffected, since an
over-approximation cannot make a proof wrong.

## Route-length hiding (P7)

What was run: TI with a corrupt final hop, with the honest hop at positions
one and two of three-hop routes and position one of two-hop routes. In each,
the right world's onion is shorter than the left world's by the honest hop's
position, and the hops after the honest one cannot tell the two apart. With
zero padding they can, at every position.

What is argued from it: no hop after an honest hop learns how many hops came
before it, because the packet's length is fixed (four slots in the model,
`1 + C + R + 32` bytes in the format) and its tail is indistinguishable from
that of a route starting at the honest hop's successor.

What it does not show. Hops before the first honest hop see the whole
route's construction from the front and can count the hops up to the honest
one; no format hides that from a coalition that includes the first hop.
Frames of different lengths are not in the model, so the claim that random
padding and keystream filler look alike byte for byte, whatever the frame
lengths, rests on the stream cipher being a PRG, not on this model. Routes
of more than three hops, and more than one challenge, are not run. And as
the plan says, payload contents, amounts, expiries and timing tell a hop a
great deal about its position, and none of that is the packet format's to
hide.

## Two honest hops

`two-honest.pv` is `sphinx.pv` with two honest hops, each with its own key
and replay log, on routes that pass through both (both orders, adjacent and
not, with a corrupt hop before, between and after), plus routes on which the
adversary picks every key. Failure messages are left out. With the
implicit and the explicit KEM, the integrity queries (P4) hold at both
hops, every payload addressed to either honest hop stays secret (P5), and
each hop forwards at most once per secret (P8). With the routing info out of
the HMAC (`broken-mac-no-ri.pvl`), the first P4 query is false and the
second cannot be proved, as with one honest hop.

## The ciphertext under the HMAC, in the trace model

`sphinx.pv` with `kem-malleable.pvl` gives the same results as with
`kem-implicit.pvl`, with the HMAC as specified and with
`broken-mac-no-ct.pvl`. So leaving the ciphertext out of the HMAC breaks
none of P4, P5, P8 and P10 as step 2 states them, even with a KEM that does
not bind. That is because those queries are about the secret, not the
ciphertext: a mauled packet carries the same secret, so it is accepted with
the same contents, and the replay log, which is keyed on the secret, rejects
it if the original came first. What it does break is LU, above. The
specification's statement that two packets with one replay tag "carry the
same ciphertext, up to the negligible probability the KEM requirements
allow" is the KEM's job; the HMAC's coverage is what keeps a non-binding KEM
from turning into a linking attack.

## What is not here

- Frames of different lengths, routes longer than three hops, and more than
  one challenge or any other honest traffic.
- A second honest hop in the equivalence games. `two-honest.pv` is a trace
  model.
- The XOR algebra of the stream cipher in the games. The slots are opaque,
  and the adversary's power over them is replacement. The Tamarin model
  checks the XOR case for integrity of forwarding, not for an equivalence.
- Failure messages, which are outside the games, as the plan says.
- Timing, dropping, delaying and probing.
