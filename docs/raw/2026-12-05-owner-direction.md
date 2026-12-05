# Owner direction, session of 2026-12-05

Source: messages typed by the repository owner (roasbeef) to the agent during
the session that created this repository, on 2026-12-05. Each quote is
verbatim, typos included. Nothing here is the agent's wording.

## The brief

> basically using ML-KEM for the sphinx system, making an effective replacement for portions of the onion routing BOLT

> in this repo, we'll implement e2e this idea, with solid documetnation and also a LLM wiki along the way: https://gist.githubusercontent.com/karpathy/442a6bf555914893e9891c11519de94f/raw/ac46de1ad27f92b28ac95459c782c07f6b8c964a/llm-wiki.md

> check out roasbeef/loom and adopt it's next.md and execution system

> along the way we shoudl fashion the code such thta we can easily swap out the base ML-KEM for https://eprint.iacr.org/2026/2730

## On Kaiburr

> the general idea is that kaiburr can actually give us additiona breathing room

## On secp384k1 and the hybrid

> one other thing to look at is: https://github.com/Roasbeef/secp384k1 as if ther's now an N/3 speed up in finding ecdlog, this gives us additioanl room and can keep the hybrid ream alive

## On the specification

> we'll also write an RFC-like specification for this, which will end up replacing tehe current onion routing BOLT for lightning specs

## On formal methods

> finally we should think about how we can use formal systems like: Lean, P PlusCal, ProVerif to prove our new scheme secure, etc, etc

## On documentation

> also use /arch-doc as needed for the new documentation, and wiki, etc
