# Tamarin model of the tagging adversary

Part of step 3 of the [formal plan](../plan.md). The step 2 ProVerif model
could not express an adversary who flips bits of an encrypted field whose
contents it does not know: the rule for it made ProVerif diverge. That is
the tagging adversary that layer unlinkability is about. Tamarin has XOR as
a built-in equational theory, so this model states the stream cipher as XOR
and lets the adversary XOR any value into a field in transit.

This is a second model of part of the same protocol as the
[ProVerif models](../proverif/README.md), which the plan says not to have
without a reason. The reason is the one above: the XOR algebra is the
property under test, and ProVerif does not terminate with it. The model is
kept to the one question ProVerif cannot ask, and every other property stays
in ProVerif.

A result here is a statement about an abstraction in which the KEM, the
HMAC and the keystream are ideal and messages are terms. It is not a proof
that the scheme is secure, and it says nothing about a quantum adversary.

## Running

```bash
docs/formal/tamarin/run.sh
```

It proves every lemma of `tagging.spthy` as specified and with the routing
info left out of the HMAC (`-D=NORI`), and compares the outcome of each
lemma with `expected/`. It takes a few seconds and needs tamarin-prover
1.12.0 with maude; see [execution.md](../../execution.md), section 7.
`run.sh --update` rewrites the expected files. `make tamarin` runs it;
`make check` does not.

## Files

| File | Contents |
|---|---|
| `tagging.spthy` | The model and its lemmas. `-D=NORI` selects the broken HMAC. |
| `run.sh`, `expected/` | The runner and the results it checks against. |

## What is modelled

One honest hop H with one long-term key, an honest origin node that builds
one packet for H, and an adversary that controls the network and picks the
associated data. The KEM is public-key encryption of a fresh secret, so one
ciphertext has one secret. The packet's routing info is one field that H
does not read: the part addressed to the hops after it. The origin node
fills it with a fresh name, which stands for content that only the origin
node knows, and XORs it with H's keystream. H checks the HMAC over the
ciphertext, the routing info and the associated data, records the secret in
the replay log, XORs its keystream off, and forwards the result.

The adversary has Tamarin's whole XOR theory: it can XOR anything it knows
into anything it holds, and Tamarin reasons about the cancellations that
follow. So it can take the packet, XOR a value `d` into the routing info
without knowing what is under it, and send that to H.

## What is abstracted, and what that costs

**One field.** H's own frame (its payload, `next_hmac` and the next
ciphertext), the frame parse, the final-hop check and the filler are left
out. An earlier version had them, with H's frame as three XORed fields and
the forwarded part as a second slot; with them, the lemmas that hold for
the design were proved, but the search for the attack on the broken variant
did not finish: not in five minutes with the default heuristic, and not in
four with any of the heuristics `C`, `c`, `i` and `I` or the search orders
`BFS` and `SEQDFS`. The ProVerif games have
the frame, the slots and the filler, with the adversary's power over a slot
being replacement rather than XOR.

**One origin run, and H only processes the origin node's secret.** Two
restrictions bound the model: the origin node builds one packet, and H
processes only packets whose secret the origin node encapsulated. The
second loses nothing the adversary could learn, since a packet under a
secret the adversary chose is one it could process itself. With both
restrictions removed, no lemma finished in 200 seconds.

**The replay log is a restriction**, as in step 2: H records a secret at
most once.

## Results

As tamarin-prover 1.12.0 reported them on 2026-12-05, and as
`expected/tagging-spec.txt` and `expected/tagging-mac-no-ri.txt` hold.

| Lemma | Statement | As specified | HMAC without routing info |
|---|---|---|---|
| `sanity_forward` | H forwards what the origin node built (exists-trace). | verified | verified |
| `forward_integrity` | Whatever H forwards is exactly what the origin node built. | verified | falsified, trace found |
| `rest_unknown_before_forward` | The adversary does not know the routing info's contents before H forwards it. | verified | verified |
| `blind_flip` | H forwards the contents XOR a nonzero `d` of the adversary's choosing (exists-trace). | falsified, no trace found | verified |

Read together: with the routing info under the HMAC, no XOR into the
routing info gets past H, for any `d`. Without it, the adversary takes the
encrypted field it does not know, XORs in `d`, and H forwards the original
contents XOR `d`, which the adversary can recognize downstream; Tamarin's
trace builds exactly that term from the observed field and `d`. The third
lemma is what makes the flip blind. For an exists-trace lemma, "falsified,
no trace found" means Tamarin proved that no such trace exists.

## What came out of it

No result found a problem with the format. The result is the one the plan
asked for: the tool finds the tagging attack on the weakened design and
proves its absence on the real one, with the adversary's XOR algebra in the
model. The broken variant is the check that the model is not too abstract.

## What is not here

- An equivalence. The tagging adversary is checked through a trace property
  here; the unlinkability games themselves are in ProVerif, with slot
  replacement as the adversary's power over unknown fields.
- H's frame, the filler, and routes of more than one hop after H.
- More than one packet from the origin node, and packets under secrets the
  adversary chose.
