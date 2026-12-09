# ProVerif model of route blinding by a delegated key

[ADR-005](../../../adr/005-route-blinding-by-delegated-key.md) chose
construction A of the design note on
[route blinding with a KEM](../../../wiki/concepts/route-blinding.md): the
recipient encapsulates to each blinded hop's node key, derives a whole KEM
key pair for the hop from the shared secret, and publishes the public half
as the hop's blinded node id. The ADR says the construction "has not been
modelled". This directory models it in the symbolic (Dolev-Yao) model, with
queries for the three properties the design note asks a replacement for
BOLT 4's blinding to keep, and for what the recipient can do because it
knows every delegated key.

A result here is a statement about an abstraction in which the KEM, the
key derivation, the MAC and both ciphers are ideal and messages are terms,
not bytes. It is not a proof that the construction is secure, and it says
nothing about a quantum adversary or about the hybrid combiner. Nothing in
this directory is specified or implemented in Go; the model follows the ADR
and the design note, not code.

## Running

```bash
make proverif-blinding
```

That runs `run.sh`, which checks 13 runs, four at a time, and compares each
one's results with the file of the same name in `expected/`. It took 455
seconds on the development machine. It needs ProVerif 2.05; see
[execution.md](../../../execution.md), section 7. Neither `make check` nor
`make proverif` runs it. `run.sh --update` rewrites the expected files.
They are the claims this page makes, so read the diff before committing
one.

## Files

| File | Contents |
|---|---|
| `prims.pvl` | Types, links, key derivation, the MAC, the onion cipher, the AEAD of the encrypted recipient data, the payload and instruction formats. |
| `spec.pvl` | The two derivations construction A fixes: the delegated private key and the key of the encrypted recipient data, both from the path secret. |
| `broken-*.pvl` | The same with one derivation broken on purpose. |
| `hop.pvl` | A node processing a packet, an honest recipient building a path, an honest sender building an onion over one. |
| `blind.pv` | Trace model with an honest recipient: payload secrecy, secrecy of the delegated keys, integrity of the encrypted recipient data. |
| `recipient.pv` | Trace model with the adversary as the recipient: what it can and cannot read. |
| `equiv.pv` | Equivalence: the blinded path does not say which of two honest nodes its blinded hop is. |
| `run.sh`, `expected/` | The runner and the results it checks against. |

A run loads `prims.pvl`, a KEM library from the directory above
(`kem-implicit.pvl`, `kem-explicit.pvl` or `kem-leaky.pvl`, all unchanged),
a protocol library from this directory, and `hop.pvl`, in that order,
before one of the three models.

## What is modelled

The path has three hops: an introduction node I, a blinded hop B, and the
recipient's own final hop R. An honest sender puts one ordinary hop X in
front of it. That is the smallest path with a blinded hop that is neither
the introduction node nor the recipient.

| Model | ADR-005 and the design note |
|---|---|
| `Path` | The recipient computes `(pc_i, ss_i) = Encaps(N_i)` for each hop, the instructions `instr(next node, pc_(i+1))` (or `endpath` for its own hop) encrypted under `rhoB(ss_i)`, and the delegated private key `dsk(ss_i)` for B and R. It publishes I's key, `pc_0`, and for each hop the encrypted instructions and, for B and R, the delegated public key. |
| `dsk`, `rhoB` | `DeriveKeyPair(Expand("blinded_node_key", ss))` and the key of `encrypted_recipient_data`, each a one-way function of the path secret. |
| `Send` | The sender encapsulates to I's real key, puts `pc_0` and I's encrypted instructions in I's payload, encapsulates to each delegated public key for B and R, and puts their encrypted instructions in their payloads. Two ciphertexts per blinded hop: the recipient's path ciphertext and the sender's onion ciphertext. |
| `Proc` without a path ciphertext | An ordinary hop or the introduction node, under the node key. The introduction node decapsulates `pc_0`, decrypts its instructions, and passes `pc_1` beside the onion to the next node. |
| `Proc` with a path ciphertext | A blinded hop. It decapsulates the path ciphertext with its node key, derives the delegated private key, processes the onion with that key and only that key, decrypts its instructions, and passes the next path ciphertext beside the onion, or ends the path. |

The path ciphertext travels beside the onion, as the ADR has it in
`update_add_htlc`, and is not under the onion's HMAC. A changed path
ciphertext gives a different delegated key, so the onion fails its HMAC;
the integrity query below covers that case.

Links are channels named by the receiving node's key. The adversary reads
and writes every link, with one exception in the equivalence, described
there.

## Results

Every line is as ProVerif 2.05 reported it on 2026-12-08, and is what the
files in `expected/` hold. The implicit-rejection and explicit-rejection
KEMs give the same results in every model.

### The honest recipient (`blind.pv`)

Honest nodes X, I, N (the blinded hop) and R (the recipient). The
adversary controls the network, reads every link including the ones out of
introduction nodes, so it holds every path ciphertext, holds every other
key, may send packets of its own to any node, and may build blinded paths
of its own through the honest nodes, since their keys are public.

| Property | Query | Result |
|---|---|---|
| Sanity | An honest sender's onion over the honest path is delivered at R, and accepted at N under the delegated key. | reachable (2 queries) |
| Payload secrecy | The adversary does not learn what the sender wrote for X, I, N or R. | true (4 queries) |
| Delegated key secrecy | No delegated private key the honest recipient derived for N, or for itself, is known to the adversary. | true (2 queries) |
| Integrity of the instructions | Instructions an honest node acts on under a path secret `kemss(k, r)` are the ones the recipient wrote for that secret, or the adversary knows `r`, which is to say it made the path ciphertext. | true |
| Integrity, rejection | No honest node acts on instructions under a secret that came from rejecting a path ciphertext. | true |

The delegated key query states "only the intended node can derive each
delegated private key" in the form a symbolic model can state: the
recipient and the node can compute it, by construction, and the adversary
cannot, even holding the path, every path ciphertext and paths of its own
through the same node. The honest recipient in this model builds its path
through I and N only. A version in which it also built paths through hops
the adversary picks did not finish for one broken variant, and adds no
knowledge the adversary lacks here. Under the explicit-rejection KEM the
rejection query says nothing, since no such secret exists.

### The adversary as recipient (`recipient.pv`)

The adversary builds a blinded path, as any recipient can, through any
nodes, honest ones included. An honest sender sends over it with the
honest X as first hop.

| Property | Query | Result |
|---|---|---|
| Can | The recipient reads what the sender wrote for the blinded hop of its own path. | false: it does |
| Can | The recipient reads what the sender wrote for its own final hop. | false: it does |
| Cannot | The recipient reads what the sender wrote for X, the hop before its path. | true: it does not |

Stated precisely, from these and the queries of `blind.pv`, all of which
hold with the adversary acting as a recipient of its own paths beside the
honest one:

- A recipient can derive the delegated private key of every hop of a path
  it built, and so can open every onion layer the sender built for those
  hops, and with it read the data the sender wrote there. In BOLT 4 it
  could not, as the design note says. This model shows it; it does not say
  whether it matters.
- A recipient cannot derive the delegated key of a path another, honest,
  recipient built, even through the same node (`blind.pv`, delegated key
  secrecy). It cannot learn what a sender writes over another recipient's
  path (`blind.pv`, payload secrecy), and it cannot make an honest node act
  on instructions inside another recipient's path (`blind.pv`, integrity).
  It cannot read the layers of hops in front of its path
  (`recipient.pv`).
- No query asks whether a recipient can learn a node's long-term key. It
  is not tested here.

What the second bullet does not cover: `recipient.pv` and `blind.pv` are
separate models. With an honest recipient's paths and an honest sender over
the adversary's paths in one model, ProVerif was stopped after twelve
minutes without a result, where each alone takes seconds. So no trace mixes
pieces of an honest recipient's path into a path the adversary hands an
honest sender.

### Identity hiding (`equiv.pv`)

An equivalence between two worlds. In the left world the honest recipient's
path goes through the honest node N1, in the right world through N2. Both
nodes, I and R run in both worlds and process any packet the adversary
sends them. The adversary is the sender, picks the first hop of an honest
sender's onions over the path, holds every other key, and may ask the
recipient for more paths through hops it picks, N1 and N2 included.

| Property | Query | Result |
|---|---|---|
| Identity hiding | The two worlds are observationally equivalent. | true, with either KEM |

The adversary reads every link but one: the link from the introduction
node to the next hop. Nothing reads it in this model, so the packet I
forwards stops there. That is an assumption, and a necessary one. Whoever
watches that link sees which node receives the packet, in BOLT 4 as here,
and an adversary that could deliver the forwarded packet to N1 and to N2
would see which one accepts it. What the equivalence says is narrower: the
blinded path itself, together with anything the adversary can get by
sending its own packets to I, N1, N2 and R, does not say which of N1 and
N2 holds the path. For a sender that is not on the path and does not watch
its links, that is property 1 of the design note.

It is not an equivalence over honest traffic through the hidden hop, since
that traffic only reaches the hop over the one unobserved link.

## Broken variants

Each breaks one derivation, and the matching property must come out false
or, for the equivalence, ProVerif must find a trace that tells the worlds
apart.

| Variant | What is broken | What changes |
|---|---|---|
| `broken-deleg-pub` | The delegated key is derived from the node's public key, not the path secret. | `blind.pv`: delegated key secrecy false for N and R, payload secrecy false for N and R. `equiv.pv`: a trace is found; a node's delegated public key is the same on every path, so the adversary compares the challenge path's with that of a path it asked for through N2. |
| `broken-deleg-ct` | The delegated key is derived from the path ciphertext, not the secret inside it. | `blind.pv`: the same four queries false; the adversary reads the path ciphertext off the link. `equiv.pv`: a trace is found, described below. |
| `broken-erd-ct` | The key of the encrypted instructions is derived from the path ciphertext. | `blind.pv`: integrity cannot be proved, with a trace in which R acts on instructions the adversary wrote; the rejection query is false. `equiv.pv`: a trace is found; the adversary decrypts I's instructions with `pc_0` and reads the next node. |
| `kem-leaky` | A KEM whose ciphertext reveals the secret (from the directory above). | `recipient.pv`: secrecy of X's data false. |

In `broken-erd-ct` the integrity query is reported as "cannot be proved"
and not false. ProVerif found a trace in which the adversary decrypts the
published instructions with the public path ciphertexts, takes `pc_2`, and
has R act on instructions of its own choosing under the secret of `pc_2`.
It then reported that it could not confirm the trace falsifies the query.
The rejection query comes out false in the same run, with no such caveat.

Two broken runs did not finish and are not in the runner: `blind.pv` with
`kem-leaky` (stopped after 170 seconds), and `blind.pv` with
`broken-erd-ct` while the honest recipient also built paths through hops
the adversary picks (stopped after six and a half minutes). So the payload
secrecy of X and I in `blind.pv` has no broken variant here. Their layers
are ordinary onion layers, the subject of P5 in the step 2 model, and the
same layer's secrecy in `recipient.pv` does fail with the leaky KEM.

## What came out of it

No query found a problem with construction A.

The trace for `broken-deleg-ct` in the equivalence is worth knowing. The
adversary takes `pc_0`, which every sender holds, and sends it to the
introduction node as if it were a blinded hop's path ciphertext, with an
onion it built under the delegated key it can now compute. I decrypts its
own instructions under the blinded-hop branch and forwards to the next node
in the clear. As specified this needs `dsk(ss_0)`, which only the recipient
and I can compute, and the path never publishes `pk(dsk(ss_0))`. A
specification should keep it that way, or say that a node treats a path
ciphertext beside the onion and one inside its payload differently.

## What the symbolic model cannot say

- Anything about lengths, bytes, the shift of the routing info or the
  filler. The onion here is one term per layer, and the stream cipher has
  none of the malleability rules of the step 2 model.
- Whether a real KEM ciphertext reveals the key it was made for. A
  symbolic `encap(pk, r)` reveals nothing about `pk` to anyone without `r`,
  so the model assumes the anonymity the design note says the KEM
  requirements do not ask for. Construction A exposes only `pc_0`, which is
  made for the public introduction node, so the published path does not
  depend on it, but `pc_1` and later travel on links and would.
- Whether `DeriveKeyPair` on a hybrid, which splits its seed, gives keys
  independent enough. The model takes the derivation as one ideal function;
  the ADR's argument about the expansion function is untouched here.
- A hop that falls back to its own node key when the delegated key fails.
  The design note's open point says a hop must refuse that, or a sender can
  test a guess at the hop's identity. Showing the attack needs the sender
  to observe whether a whole route succeeded, which this model does not
  give it, so `Proc` simply never falls back and no variant tests it.
- Failure messages. A recipient that knows a hop's delegated key can derive
  that hop's failure keys for any onion it sees, and so forge a failure
  attributed to the hop. That follows from the construction and is not
  modelled.
- Timing, amounts, and correlation of a path's many uses. The equivalence
  has the adversary ask for any number of paths, but nothing in it counts
  or times them.
- Onion messages, and paths joined from two creators, which the design
  note says its argument for the recipient has not been tested against.
