---
title: "Source: owner direction, 2026-12-05"
type: source
updated: 2026-12-05
sources: [docs/raw/2026-12-05-owner-direction.md]
---

# Source: owner direction, 2026-12-05

The instructions the repository owner gave during the session that created
this repository. The raw file quotes each message verbatim. This page says
what each one led to. These are statements of intent and motivation, not
verified technical claims.

## The directions and where they landed

| Direction | Result |
|---|---|
| Implement KEM Sphinx end to end as a replacement for parts of the onion routing BOLT | The Go module. See the [code map](../implementation/code-map.md) |
| Solid documentation and an LLM wiki | This wiki, on the pattern of [the gist](llm-wiki-gist.md) |
| Adopt loom's `next.md` and execution system | [next.md](../../next.md), [execution.md](../../execution.md), [notebook.md](../../notebook.md) |
| Make the base ML-KEM easy to swap for Kaiburr | The `kem.Scheme` seam. See [the KEM interface](../concepts/kem-interface.md) |
| Kaiburr gives additional breathing room | [Kaiburr](../schemes/kaiburr.md) is implemented behind `kem.Scheme`, with size tables |
| Look at secp384k1 to keep the hybrid alive | [DHKEM-secp384k1](../schemes/dhkem.md) and two [hybrids](../schemes/hybrids.md) |
| An RFC-like specification to replace the onion routing BOLT | The [specification draft](../../spec/pq-onion-routing.md) |
| Use formal systems to prove the scheme secure | The [formal plan](../../formal/plan.md). Its first step, the [Lean model](../../formal/lean/README.md), proves the packet algebra correct. Nothing about security is proven yet |
| Use arch-doc for documentation | The [architecture document](../../architecture.md) |

## The claim that needs a source

The secp384k1 message gives a reason: "if ther's now an N/3 speed up in
finding ecdlog, this gives us additioanl room". No paper, author or result
was named. It is not clear from the message whether the speedup is classical
or quantum, what N denotes, or whether the owner was stating a known result
or a hypothetical.

This wiki records the remark as the owner's stated motivation and treats the
underlying claim as unverified. No page should cite it as a fact about
elliptic-curve security until a source is ingested. It is tracked in
[open questions](../open-questions.md).

## Reading "breathing room"

The Kaiburr message does not say what the room is for. The natural reading,
given the paper, is security margin: room for lattice attacks to improve
without the scheme falling. That reading is this wiki's, not the owner's
words. The [size tables](../concepts/packet-sizes.md) show what the margin
costs in bytes and hops.
