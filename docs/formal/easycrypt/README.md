# EasyCrypt proof of the hybrid combiner

Step 4 of the [formal plan](../plan.md), property P9: the hybrid KEM of
`kem/hybrid.go` is IND-CCA if either half is. The full target lemma is
machine checked in EasyCrypt, in both directions, for classical
adversaries. `hybrid_cca_first` bounds the hybrid's IND-CCA advantage by the
first KEM's IND-CCA advantage and the PRF advantage of the combiner's keyed
function, each against an explicit reduction, assuming the first KEM is
perfectly correct. `hybrid_cca_second` is the same for the second KEM. The
`_delta` variants of both drop perfect correctness and add twice the KEM's
decapsulation failure probability, at the cost of assuming the adversary
terminates. Every hypothesis is a premise of the lemma that uses it; there
is no global axiom and no `admit`. What the lemmas do not say is as
important: they assume the component KEM is IND-CCA and that HMAC-SHA256
is a PRF, they say nothing about quantum adversaries, and the classical
half (the DHKEM) has no IND-CCA proof in this repository, so
`hybrid_cca_first` is conditional on an unproven claim.

## Running

```bash
make easycrypt
```

That runs `run.sh`, which checks each `.ec` file with `easycrypt compile
-no-eco` (so nothing is taken from EasyCrypt's cache), fails a file that
contains `admit` or a global `axiom`, and compares the statements each file
prints with the file of the same name in `expected/`. Those files hold the
theorems exactly as EasyCrypt states them, hypotheses included, so a change
that weakens a statement shows up as a diff. `run.sh --update` rewrites
them; read the diff before committing one. The run took under eight
seconds on the development machine. `make check` does not run it.

## Files

| File | Contents |
|---|---|
| `Combiner.ec` | The two component KEMs, the PRF, the combiner, the hybrid KEM, the clones of the standard library's KEM and PRF theories, and the two lemmas both proofs share. |
| `HybridFirst.ec` | The reductions `B1` and `C1`, the game hops, `hybrid_cca_first` and `hybrid_cca_first_delta`. |
| `HybridSecond.ec` | The same with the halves' roles exchanged: `B2`, `C2`, `hybrid_cca_second` and `hybrid_cca_second_delta`. |
| `XorAttack.ec` | The negative control: an attack on any combiner that leaves the ciphertext out, `xor_attack`. |
| `run.sh`, `expected/` | The runner and the statements it checks against. |

## Tool versions

Recorded on 2026-12-08 from `easycrypt config` and the provers themselves.

| Component | Version |
|---|---|
| EasyCrypt | git hash `r2026.10-27-g95e489c`, opam switch `pq-formal` |
| OCaml | 5.2.1 (EasyCrypt warns that OCaml 5.0 to 5.3 have a garbage collector regression; nothing here came near it) |
| Why3 | 1.9.0 |
| Alt-Ergo | 2.4.3 |
| Z3 | reported as `Z3 version 5.4.2 - 64 bit` by `z3 --version`, from Homebrew |

`easycrypt config` lists the known provers as Alt-Ergo@2.4.3,
Alt-Ergo[FPA]@2.4.3, Z3@5.4.2, Z3[counterexamples]@5.4.2 and Z3[noBV]@5.4.2.
Each file was also checked with one prover at a time (`easycrypt compile
-no-eco -p Alt-Ergo` and `-p Z3`), and every file passes with either alone.
An earlier version had one `smt` call that only Alt-Ergo could close; it was
replaced by a manual proof. The `smt` calls that remain (13 in each proof
file, 3 in `XorAttack.ec`) close case splits over the definitions of the
combiner and of hybrid decapsulation, side conditions about map lookups and
lossless distributions, and the final arithmetic over probabilities; none
carries a cryptographic argument.

## The model

**KEMs.** A component KEM is three operators: a key generation
distribution, an encapsulation distribution per public key, and a
decapsulation function `sk -> ct -> key option`. That covers any KEM that
keeps no state and decapsulates deterministically, which ML-KEM and the
hashed ElGamal DHKEM of `kem/dhkem.go` both do. Nothing assumes what
decapsulation does with a ciphertext it did not produce. ML-KEM returns a
pseudorandom key (implicit rejection) and the DHKEM returns an error on a
point that does not parse; both are instances, because the proof only ever
uses decapsulation of ciphertexts other than the challenge as the
reduction's own oracle answers, and never asks that they fail.

**The security notions.** The KEM games are the standard library's
`KeyEncapsulationMechanisms` theory: `IND_CCA_P` with the provided bit, the
modern single-stage IND-CCA game, whose decapsulation oracle
`O_CCA2_Default` refuses exactly the challenge ciphertext. Advantage is
`|Pr[main(false)] - Pr[main(true)]|`, with the random key uniform on 256-bit
words. The PRF game is the library's `PRF` theory: the keyed function
against a lazily sampled random function, key uniform on 256-bit words.

**The combiner.** Shared secrets are 256-bit words (`SharedSecretSize` is
32). The PRF `F` takes a key and an input `(index, (ct1, ct2))`, and

```text
comb ss1 ss2 c = F ss1 (1, c) XOR F ss2 (2, c)
```

matching `combine` in `kem/hybrid.go`: both ciphertexts in both PRF inputs
and an index separating the two instances. Hybrid decapsulation fails if
either half does, as in `Decapsulate`.

**What is abstracted.** The label `"pq-sphinx/hybrid/" || name` is a
constant prefix of every PRF input, so it is folded into `F`: the PRF
assumption is about the function `HMAC-SHA256(k, label || .)`, which is
what the code computes. The joint ciphertext is a pair where the code has a
byte string `ct1 || ct2`. The halves have fixed lengths and `Decapsulate`
rejects any other total length before touching a key, so the pair and the
string determine each other; that is argued from the code, not modelled.
Public keys are honest pairs; parsing is not modelled.

## What is proven

| Lemma | File | Hypotheses | Bound on the hybrid's IND-CCA advantage |
|---|---|---|---|
| `hybrid_cca_first` | `HybridFirst.ec` | `dec1_correct`: the first KEM is perfectly correct | `Adv_cca(K1, B1(RealKey, A)) + Adv_cca(K1, B1(RandKey, A)) + Adv_prf(C1(RealKey, A)) + Adv_prf(C1(RandKey, A))` |
| `hybrid_cca_first_delta` | `HybridFirst.ec` | `A_ll`: the adversary terminates when its oracle does; `kg2_ll`, `enc2_ll`: the second KEM's distributions are lossless | the same plus `2 * Pr[Correctness(K1) fails]` |
| `hybrid_cca_second` | `HybridSecond.ec` | `dec2_correct`: the second KEM is perfectly correct | the same four terms for `K2`, `B2`, `C2` |
| `hybrid_cca_second_delta` | `HybridSecond.ec` | `A_ll`; `kg1_ll`, `enc1_ll` | the same plus `2 * Pr[Correctness(K2) fails]` |
| `xor_attack` | `XorAttack.ec` | see the negative control below | advantage exactly `1 - 1/2^256` for one adversary |

Every lemma also carries the usual memory restriction: the adversary
cannot read or write the games' and reductions' global variables.
`Correctness(K)` is the library's correctness game: generate keys,
encapsulate, decapsulate, and fail if the key does not come back.

The statement of `hybrid_cca_first`, as EasyCrypt prints it, is in
`expected/HybridFirst.txt`; the others are beside it.

The proof of each direction is a chain of exact game equalities with two
assumption steps. With `M` either mode of handing the adversary its key
(`RealKey` returns the real one, `RandKey` a fresh uniform one), and the
first half as the secure one:

| Lemma | Step | How |
|---|---|---|
| `Hyb_real`, `Hyb_rand` | The library's game with `b` is the game `HG(M)` | Reordering samples. |
| `hop_kem` | `HG(M)` is the first KEM's game with the real key, against `B1(M)` | `B1` makes the second half itself and asks its own oracle for the first. At the challenge's first ciphertext, which its oracle refuses, it uses the key it was given. Exact only if that key decapsulates back: `dec1_correct`. |
| `hop_prf` | The first KEM's game with a random key, against `B1(M)`, is the real PRF game against `C1(M)` | `C1` makes both halves and asks the PRF oracle wherever the first secret is the challenge's. |
| `hop_rf` | With a random function, `RealKey` and `RandKey` give the same game | The challenge key is the random function at `(1, c*)` XORed with a value the reduction computes. The oracle refuses `c*` and queries the function only at `(1, c)` for the query `c`, so the point `(1, c*)` is never read again and the key is uniform. |
| `kem1_upto`, `bad1_corr`, `kem1_close` | `hop_kem` with a failure rate | An up-to-bad step: the games agree unless the challenge's first ciphertext fails to decapsulate to its key, an event fixed before the adversary runs, whose probability is the correctness game's. |

The resources of the reductions are read off their code, not checked by
EasyCrypt, which counts no queries here. Each reduction runs the adversary
once. `B1` answers each decapsulation query with at most one query to its
own oracle. `C1` makes one PRF query for the challenge and at most one per
decapsulation query.

## Findings about the instantiation

These are the points where the code differs from a textbook presentation,
and what the proof says about each.

**The split-key PRF notion is not needed.** The plan was to prove, or take
as a named axiom, that `F(k1, 1 || x) XOR F(k2, 2 || x)` is a split-key PRF
in Giacon, Heuer and Poettering's sense, and then apply their theorem. The
proof here does neither: it reduces the hybrid directly to the plain PRF
security of `F` under one uniform key. That route is shorter, and it avoids
a trap. If a split-key PRF game lets the adversary choose the other key
afresh for each query, the XOR of two PRF calls fails it: two queries on the
same `x` with other keys `k2` and `k2'` return values whose XOR is
`F(k2, 2 || x) XOR F(k2', 2 || x)`, which the adversary can compute. In the
KEM game that cannot happen, because the other half's key is a function of
the ciphertext, and the ciphertext is in the PRF input. Whether the paper's
definition is the one that fails was not checked: the paper could not be
fetched (see below).

**The index byte is not used.** No step of the proof depends on the two PRF
instances being distinct functions. This was measured, not only argued: in a
scratch copy with both indices set to 1 in `comb` and in the reductions,
`Combiner.ec`, `HybridFirst.ec` and `HybridSecond.ec` all checked with exit
0. The byte costs nothing and does no harm. It would matter only if the two
halves' secrets could be equal or related, which independent key generation
rules out in this game.

**The label is not used either.** It is a constant prefix, part of what the
PRF assumption is about.

**Implicit rejection.** ML-KEM's pseudorandom key on an invalid ciphertext is
covered: no step assumes decapsulation fails. The second half's secret at a
mauled second ciphertext is whatever `dec2` returns, and the reduction gets
it from its own oracle.

**Decapsulation failure.** ML-KEM is not perfectly correct, and it is the
second half of every hybrid `kem/hybrid.go` defines, so `hybrid_cca_second`
with `dec2_correct` does not apply to those hybrids as they are.
`hybrid_cca_second_delta` does, and its extra term is twice ML-KEM's failure
probability. For the first half, a DHKEM, perfect correctness holds given
the group laws; `KemDH.lean` in the [Lean model](../lean/README.md) proves
that for hashed ElGamal over an abstract group, which is the hypothesis
`dec1_correct` asks for.

**The classical half.** `hybrid_cca_first` reduces the hybrid to the DHKEM's
IND-CCA security. That security is not proven anywhere in this repository;
the [hybrids page](../../wiki/concepts/hybrid-kems.md) says so. So the
statement "the hybrid is secure against a classical adversary who breaks
ML-KEM" is, after this work, exactly as strong as the unproven claim that
the hashed ElGamal DHKEM is IND-CCA.

**Classical adversaries only.** EasyCrypt reasons about classical
probabilistic programs, so every lemma here is about classical adversaries.
Issue <https://github.com/Roasbeef/pq-sphinx/issues/1> asks whether the
combiner's proof holds in the quantum random oracle model. The proof here
uses no random oracle at all: HMAC-SHA256 is assumed to be a PRF, a
standard-model assumption, and the only random function is the one the PRF
game introduces, which only the reductions query. The following is argued,
not checked. A version for quantum adversaries would need (1) the
component KEM's IND-CCA security against quantum adversaries, which for
ML-KEM is itself a quantum random oracle model result about its hashes;
(2) HMAC-SHA256 to be a PRF against quantum adversaries making classical
queries, since the PRF key is secret and the adversary never evaluates the
function itself; and (3) the reductions to remain valid, which is plausible
because each runs the adversary once, straight through, without rewinding,
and answers classical decapsulation queries. Checking that would take a
tool with a quantum program logic, such as qRHL or EasyPQC, not this
development.

## Negative control

`xor_attack` in `XorAttack.ec` replaces the combiner with
`p1(ss1) XOR p2(ss2)` for arbitrary functions `p1` and `p2`. With both the
identity it is plain `ss1 XOR ss2`; with `p_i = F(., (i, c0))` for a fixed
`c0` it is the Go combiner with the ciphertext removed from the PRF input.
The lemma shows an adversary whose IND-CCA advantage is exactly
`1 - 1/2^256`. Its hypotheses are that the second KEM's key is a public
function `g` of its ciphertext (`dec2_pub`, `enc2_pub`), that some `flip`
gives a different second ciphertext (`flip_ne`), that the first KEM is
perfectly correct (`dec1_correct`), and that all four KEM distributions are
lossless. Nothing is assumed about the first KEM's security, so it can be
IND-CCA secure, and the hybrid is still broken.

The hypotheses can all hold at once: take a second KEM whose ciphertexts
are bits, chosen uniformly, with `g` any function of the bit and `flip`
negation, and a first KEM that is perfectly correct, such as hashed
ElGamal. That instance is argued here, not built in EasyCrypt.

The adversary asks to decapsulate the challenge with only its second half
changed. That is a different ciphertext, so the oracle answers, and the
answer is `p1(ss1*) XOR p2(g(c2'))`, from which the adversary recovers
`p1(ss1*)` and then the real key. This is where the positive proof would
break: in `hop_rf` the same query reaches the random function at
`(1, (c1*, c2'))`, a fresh point, because the changed ciphertext is in the
input. Without the ciphertext in the input, the query reaches the
challenge's own point, and the step that makes the challenge key uniform
has nothing to stand on.

## The paper

The brief asked for the Giacon, Heuer and Poettering paper ("KEM
Combiners", ePrint 2018/024) to be read for its split-key PRF definition,
its theorem and the lemma about the XOR of PRFs. On 2026-12-08 the ePrint
PDF returned a bot-check page rather than the paper, and the publisher's
copy redirected to a sign-in page, so it was not read. No theorem or lemma
number from it is cited here, and nothing in this development depends on
it: the proof is direct, and its assumptions are the IND-CCA security of
one component KEM and the PRF security of `F`. The ePrint abstract, which
did load, describes black-box combiners that are CCA secure if at least one
ingredient KEM is, some under standard assumptions.

## Not done

- No resource accounting in EasyCrypt: the query counts above are read off
  the code.
- No IND-CCA proof for the DHKEM, and no bound on ML-KEM's failure
  probability: both are inputs to the lemmas, not results.
- Nesting. The hybrid is itself a stateless KEM with deterministic
  decapsulation, so a nested hybrid is in principle an instance of these
  lemmas with a hybrid as one component. That instantiation was not
  carried out.
- Nothing about quantum adversaries, as above.
