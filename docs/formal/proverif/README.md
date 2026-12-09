# ProVerif model of the header

Step 2 of the [formal plan](../plan.md): KEM Sphinx as a protocol in the
symbolic (Dolev-Yao) model, with queries for integrity (P4), payload
secrecy (P5), replay safety (P8) and failure attribution (P10).

A result here is a statement about an abstraction in which the KEM, the
HMAC and the stream cipher are ideal and messages are terms, not bytes. It
is not a proof that the scheme is secure, it says nothing about a quantum
adversary, and it does not cover unlinkability, which is step 3.

## Running

```bash
make proverif
```

That runs `run.sh`, which checks six variants of the model side by side and
compares each one's `RESULT` lines with the file of the same name in
`expected/`. It takes about two minutes and needs ProVerif 2.05; see
[execution.md](../../execution.md), section 7. `make check` does not run it.
`run.sh --update` rewrites the expected files. They are the claims this
page makes, so read the diff before committing one.

## Files

| File | Contents |
|---|---|
| `prims.pvl` | Types, key derivation, the MAC, the stream cipher and what an attacker can do to its ciphertexts, the frame. |
| `kem-implicit.pvl` | A KEM that returns an unrelated secret for a ciphertext it did not expect, as ML-KEM does. |
| `kem-explicit.pvl` | A KEM that fails on such a ciphertext, as a Diffie-Hellman KEM does on an invalid point. |
| `spec.pvl` | The packet HMAC and the failure tag as specified, and the replay log. |
| `broken-*.pvl` | The same with one thing removed on purpose. |
| `sphinx.pv` | The honest hop, the origin node for routes of one to three hops, and the queries. |
| `run.sh`, `expected/` | The runner and the results it checks against. |

A variant is `prims.pvl`, one KEM library and one protocol library, loaded
with `-lib` in that order before `sphinx.pv`.

## What is modelled

There is one honest hop with one long-term key. The adversary controls the
network and holds every other key.

| Model | Specification |
|---|---|
| `encap`, `kemss`, `decap`, `rej` | `Encaps` and `Decaps`. One ciphertext decapsulates to one secret, which is the binding the KEM requirements ask for. |
| `rho`, `mu`, `um`, `ammag`, `rtag` | The five key types of "Key generation", each a one-way function of the secret. |
| `pmac(mu, version, ct, routing_info, ad)` | The packet HMAC and its input. |
| `senc(rho, frame(payload, next_hmac, tail))` | One hop's layer of `routing_info`. For a forwarding hop the tail is the pair of the next ciphertext and the next hop's routing info. For the final hop `next_hmac` is the constant `zero` and the tail is a fresh name, standing for the random padding. |
| `Hop` | "Onion decryption": the version check, decapsulation, the HMAC check before anything is decrypted, the frame parse, the replay log, then either the end of the route or the forwarded packet. The hop takes the associated data from the adversary with each packet. |
| `Origin1`, `Origin2`, `Origin3` | "Packet construction" for one, two and three hops. |
| The two extra branches of `Hop`, and the end of each origin | "Returning errors": the erring hop's tagged and encrypted message, an intermediate hop's extra layer, and the origin node removing layers and checking the tag at each position. |

The origin node runs in nine arrangements. In six, the honest hop is at a
fixed position of a route of one, two or three hops, the payload addressed
to it is a secret, and the adversary supplies every other key and payload.
In three more (`any1`, `any2`, `any3`) the adversary supplies every key and
every payload, and may put the honest hop's key anywhere, any number of
times.

## What is abstracted, and what that costs

**The stream cipher is encryption of a term.** XOR, byte offsets, the shift
of the routing info and the filler do not exist here. Those are the subject
of the [Lean model](../lean/README.md), and this model assumes its result:
that what a hop forwards is what the origin node authenticated for the next
hop.

**Malleability is partial.** A stream cipher lets anyone change a ciphertext
without the key. `prims.pvl` gives the adversary rules that replace any one
field of an encrypted frame or failure message whose current contents it
knows. Two things a real attacker can also do are missing. Flipping bits of
a field with unknown contents is not expressed, because a rule for it made
ProVerif build ever larger terms and not terminate. And the rules are one
layer deep, where a change to the real outer routing info also changes the
frames nested inside it.

**Decryption of garbage fails.** A real hop that decrypts bytes it did not
expect gets other bytes. Here `sdec` fails unless the term is an encryption
under that key. Since the HMAC is checked first, this only matters for
packets built by someone who knows the hop's secret.

**The replay log is an assumption.** `spec.pvl` states as a restriction that
a replay tag is recorded by at most one run of the hop. That is the log's
contract (atomic, never forgets), not something the model derives. What P8
then checks is that the tag is a function of the right thing and that the
forward happens only after the tag is recorded.

**Two fields of the HMAC input are not tested.** Taking the ciphertext out
of the HMAC changes no result, because the model's KEM already ties one
ciphertext to one secret, which the specification requires of a real KEM
and calls the HMAC's coverage a second check on. The version is in the same
position, since the model has one version.

**One honest key.** A route with two different honest hops is not modelled.

**The failure path is simplified.** The message has no length fields or
padding, and the origin node's "try each position in order" is a choice
among positions with no order.

## Results

Every line is as ProVerif 2.05 reported it on 2026-12-05, and is what
`expected/spec-implicit.txt` and `expected/spec-explicit.txt` hold. Both
KEM variants give the same results. The third P4 query says nothing under
explicit rejection, where no such secret exists.

| Property | Query | Result |
|---|---|---|
| P4, integrity | If the origin node built a frame under a secret, the honest hop accepts under that secret only that payload, associated data, `next_hmac` and tail. | true |
| P4, integrity | A packet the honest hop accepts was built by the origin node for that hop, or by a party that knows the randomness of the encapsulation. | true |
| P4, integrity | The honest hop never accepts under a secret that came from rejecting a ciphertext. | true |
| P5, payload secrecy | The adversary does not learn the payload addressed to the honest hop, at each of the six positions. | true (6 queries) |
| P8, replay safety | The honest hop forwards at most once per secret. | true, given the replay log |
| P10, failure attribution | A failure the origin node attributes to the honest hop was produced by the honest hop, with that message. | true |

The first P4 query includes the associated data, so it covers the
requirement in the plan that the challenge packet under a different `ad` be
rejected.

The remaining queries are sanity checks, and each is expected to come out
false, which is how ProVerif reports that something can happen. They show
that the honest hop accepts an honestly built packet in each of the nine
arrangements, that it forwards one at each position that has a successor,
that a failure is attributed to it at each position, and that the adversary
reads a payload sent to a key it owns.
Without these, a model in which nothing runs would pass every query above.

## Broken variants

Each removes one thing, and ProVerif has to report the matching property as
false. A model that still proved it would be too abstract to trust.

| Variant | What is removed | What becomes false |
|---|---|---|
| `broken-mac-no-ad` | The associated data, from the HMAC input | P4, first query |
| `broken-mac-no-ri` | The routing info, from the HMAC input | P4, first query |
| `broken-no-replay` | The replay log | P8 |
| `broken-failure-key` | The secret, from the failure tag's key | P10 |

In the two HMAC variants the second P4 query comes out "cannot be proved"
and not false. Nothing else changes in any variant.

There is no broken variant for P5. Two were tried, a KEM whose ciphertext
reveals the secret and a stream key that is a public constant, and ProVerif
did not finish on either: it was stopped after about seven minutes on the
first and ten on the second. The sanity query on a payload
sent to the adversary's own key is what stands in for one.

## What came out of it

No query found a problem with the format. Three things about the model are
worth knowing.

The first version of `broken-mac-no-ri` still proved P4. With encryption as
an opaque term, nobody without the key could produce a second ciphertext,
so the HMAC's coverage of the routing info was never tested. The
replacement rules in `prims.pvl` were added for that, and the variant now
fails as it should. This is the reason the routing info has to be under the
HMAC, shown by the tool and not only argued: with a stream cipher, a party
that knows a payload can substitute another.

ProVerif's restrictions cannot mention time, so "recorded at most once" is
stated with a fresh identifier per run of the hop.

The second P4 query had to name the encapsulation randomness. Stated as
"or the adversary knows the secret", ProVerif could not prove it, though
the adversary can compute the secret from the randomness.

## What is not here

- Layer unlinkability and tail indistinguishability (P6, P7). They are
  equivalences, step 3 of the plan, and have their own models in this
  directory; see below.
- The bounded path (P11) and wrap resistance (P12). Both depend on lengths
  and on the stream cipher as more than a black box.
- Anything about the hybrid combiner (P9), which is a computational
  question.
- A crash between recording a tag and forwarding. That is step 5.

## Step 3

The unlinkability games, a route through two honest hops, a KEM that does
not bind its ciphertext, and a broken variant for payload secrecy are in
the same directory, with their own primitives, runner and expected results.
[unlinkability.md](unlinkability.md) describes them, including the answer
to two gaps listed above: the HMAC's coverage of the ciphertext, and a
broken variant for P5 that terminates. The files above are unchanged by
that work, and `run.sh` checks the same six variants it did.

## Route blinding

Construction A of ADR-005, the delegated KEM key, is modelled in
[blinding/](blinding/README.md), with payload secrecy, secrecy of the
delegated keys, integrity of the encrypted recipient data, what a recipient
can read on its own path, and identity hiding of the blinded hop as an
equivalence. It loads this directory's KEM libraries unchanged and has its
own primitives, runner and expected results. `make proverif-blinding` runs
its 13 jobs in about eight minutes; neither `make check` nor `make
proverif` runs it.
