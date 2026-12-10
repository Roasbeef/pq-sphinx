---
title: Overview
type: overview
updated: 2026-12-09
sources: [docs/adr/008-secp512k1-dhkem.md, docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md, docs/raw/2026-12-05-eprint-papers.md, docs/raw/2026-12-05-owner-direction.md, packet.go, process.go, kem/kem.go, docs/formal/lean/README.md, docs/formal/proverif/README.md]
---

# Overview

This repository implements a post-quantum replacement for the onion packet
of Lightning's BOLT 4. Today's packet is classical Sphinx: one secp256k1
point in the header, which each hop
[blinds](concepts/classical-sphinx-blinding.md) for the next. Shor's algorithm
breaks the Diffie-Hellman step, and ML-KEM has no operation that could stand
in for blinding. The fix, due to David Stainton, is
[KEM Sphinx](concepts/kem-sphinx.md): the sender encapsulates to every hop up
front and ships one KEM ciphertext per hop.

The project has four parts. The Go module is the implementation. The
[specification draft](../spec/pq-onion-routing.md) is meant to grow into the
text that replaces BOLT 4. The [formal plan](../formal/plan.md) says how the
scheme might be proven. This wiki is the knowledge base that connects them to
their sources.

## Where it stands

As of 2026-12-05 the packet code works end to end: construction, per-hop
processing, replay tagging and the failure-message return path, all under
any of eleven KEMs. On 2026-12-07 three more were added, a DHKEM over NIST
P-521 and its two hybrids, for fourteen. On 2026-12-09 three more were added, a DHKEM over secp512k1 and its two hybrids, for seventeen ([ADR-008](../adr/008-secp512k1-dhkem.md)). The tests pass, including a comparison against the
standard library's ML-KEM, a set of committed
[test vectors](implementation/test-vectors.md), and BOLT 4's own failure
test vector, which the failure path reproduces byte for byte. Three
functional properties (the round trip, the filler, and parser safety) are
proven in Lean over a hand-written model of the packet algebra, and the
failure path and the KEM interface are modelled there too; see the
[Lean model](../formal/lean/README.md). Goose and Perennial prove several Go
functions, `Process` among them, against that model under named contracts
([Goose proofs](../formal/goose/README.md)). Integrity, payload secrecy,
replay safety and failure attribution are checked in a symbolic
[ProVerif model](../formal/proverif/README.md) with ideal primitives, one
honest hop and routes of one to three hops, and layer unlinkability and tail
indistinguishability are checked there as equivalences
([unlinkability](../formal/proverif/unlinkability.md)). Route blinding by a
delegated key is modelled symbolically too. The hybrid combiner's robustness
is bounded in EasyCrypt and in Lean over VCV-io, for classical adversaries.
These are results about models with stated assumptions. Nothing about the
scheme's security is proven, and no outside party has reviewed the code or
the format. [One page](formal-verification.md) lists every result with its
limits. The
[security properties](concepts/security-properties.md) page separates what is
argued, what is tested and what is open.

## How the pages fit together

Start with [classical Sphinx blinding](concepts/classical-sphinx-blinding.md)
for the problem and [KEM Sphinx](concepts/kem-sphinx.md) for the solution.
The wire format is on [packet format](concepts/packet-format.md), with the
two subtle parts split out: the [filler](concepts/filler.md) and the
[key schedule](concepts/key-schedule.md).
[Replay protection](concepts/replay-protection.md) and
[failure messages](concepts/failure-messages.md) cover what a hop does besides
forwarding.

The cost of the change is size. [Packet sizes](concepts/packet-sizes.md) has
the tables, generated from the code.

The KEM is a parameter. [The KEM interface](concepts/kem-interface.md)
describes the seam, and each scheme has a page:
[ML-KEM](schemes/ml-kem.md), the [Diffie-Hellman KEMs](schemes/dhkem.md),
the [hybrids](schemes/hybrids.md) built with the
[combiner](concepts/hybrid-kems.md), and [Kaiburr](schemes/kaiburr.md), which
is implemented here and checked against its authors' reference code.

For the code, read the [code map](implementation/code-map.md), then
[testing](implementation/testing.md). The repo-level
[architecture document](../architecture.md) draws the same code as diagrams.

The [open questions](open-questions.md) page lists what is undecided, and
the pages under `sources/` summarize each input:
[the Delving post](sources/delving-pq-lightning.md),
[Stainton's paper](sources/stainton-pq-sphinx.md),
[the Kaiburr paper](sources/kaiburr-paper.md),
[the secp384k1 repository](sources/secp384k1-repo.md),
[BOLT 4 as lightning-onion implements it](sources/bolt4-lightning-onion.md),
[the owner's direction](sources/owner-direction.md) and
[the LLM wiki gist](sources/llm-wiki-gist.md) this wiki is patterned on.

## Working documents outside the wiki

[next.md](../next.md) is the handoff: where the tree is and what to do next.
[execution.md](../execution.md) is how work gets done and verified here.
[notebook.md](../notebook.md) is the dated lab notebook. Decisions with
lasting consequences are recorded under [adr/](../adr/README.md).
