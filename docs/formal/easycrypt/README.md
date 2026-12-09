# EasyCrypt proof of the hybrid combiner

Step 4 of the [formal plan](../plan.md), property P9: the hybrid KEM of
`kem/hybrid.go` is IND-CCA if either half is. This directory proves that
statement in EasyCrypt for one key pair and one challenge ciphertext,
against classical adversaries, and nothing wider.

`hybrid_cca_first` bounds the hybrid's IND-CCA advantage by the first KEM's
IND-CCA advantage plus the PRF advantage of the combiner's keyed function,
each against an explicit reduction, assuming the first KEM is perfectly
correct. `hybrid_cca_second` does the same for the second KEM. The `_delta`
variants drop perfect correctness, add twice the KEM's decapsulation
failure probability to the bound, and assume the adversary terminates. All
four hold for any PRF input in which the secure half's PRF sees the other
half's ciphertext. The Go combiner meets that condition, and so does the
two-KEM combiner in Stainton's paper. `xor_attack` shows that combiners
which fail it are broken. Every hypothesis is a premise of the lemma that
uses it; there is no global axiom and no `admit`.

The lemmas take three things as given: the component KEM is IND-CCA,
HMAC-SHA256 is a PRF, and the adversary is classical. The classical half
(the DHKEM) has no IND-CCA proof in this repository, so `hybrid_cca_first`
depends on a claim nobody has proven.

**Scope: one user, one challenge.** The game has one hybrid key pair and
one challenge ciphertext. Sphinx does not look like that: a node's key
receives an encapsulation for every packet routed through it. Applying
these lemmas to the packet format needs a multi-challenge IND-CCA notion
for the hybrid, or a hybrid argument from one challenge to many, which
loses a factor of the number of challenges in the bound. The standard
library's KEM theory has no multi-challenge or multi-user IND-CCA notion.
It does have `GlobalHybrid.ec`, a generic hybrid-argument theory, but that
was not instantiated here because doing so is a project of its own.

## Running

```bash
make easycrypt
```

That runs `run.sh`. For each `.ec` file it:

- checks the file with `easycrypt compile -no-eco`, so nothing comes from EasyCrypt's cache;
- fails the file if it contains `admit` or a global `axiom`;
- compares the statements the file prints with the file of the same name in `expected/`.

The expected files hold the theorems exactly as EasyCrypt states them,
hypotheses included, so a change that weakens a statement shows up as a
diff. `run.sh --update` rewrites them; read the diff before committing one.
A run took under eight seconds on the development machine. `make check`
does not run it.

## Files

| File | Contents |
|---|---|
| `Combiner.ec` | The component KEMs, the PRF and its input functions `in1` and `in2`, the combiner, the hybrid KEM, and clones of the standard library's KEM and PRF theories. It also holds the lemmas that the Go and cross inputs separate and that the own-ciphertext input does not, plus the two game lemmas both proofs share. |
| `HybridFirst.ec` | The reductions `B1` and `C1`, the game hops, `hybrid_cca_first` and `hybrid_cca_first_delta`. |
| `HybridSecond.ec` | The same with the halves' roles exchanged: `B2`, `C2`, `hybrid_cca_second` and `hybrid_cca_second_delta`. |
| `XorAttack.ec` | The negative control `xor_attack`. |
| `run.sh`, `expected/` | The runner and the statements it checks against. |

## Tool versions

Recorded on 2026-12-08 from `easycrypt config` and from the provers.

| Component | Version |
|---|---|
| EasyCrypt | git hash `r2026.10-27-g95e489c`, opam switch `pq-formal` |
| OCaml | 5.2.1. EasyCrypt warns that OCaml 5.0 to 5.3 have a garbage collector regression; nothing here came near it. |
| Why3 | 1.9.0 |
| Alt-Ergo | 2.4.3 |
| Z3 | from Homebrew; `z3 --version` reports `Z3 version 5.4.2 - 64 bit` |

`easycrypt config` lists the known provers as Alt-Ergo@2.4.3,
Alt-Ergo[FPA]@2.4.3, Z3@5.4.2, Z3[counterexamples]@5.4.2 and Z3[noBV]@5.4.2.
Each file was also checked with one prover at a time (`easycrypt compile
-no-eco -p Alt-Ergo` and `-p Z3`) on the tree as committed, and every file
passed with either prover alone. An earlier version had one `smt` call that
only Alt-Ergo could close; it was replaced by a manual proof.

The proofs use `smt` in 29 places: 13 in each proof file and 3 in
`XorAttack.ec`. Those calls close case splits over the definitions of the
combiner and of hybrid decapsulation, side conditions about map lookups and
distributions, and the final arithmetic over probabilities. None of them
carries a cryptographic step.

## The model

**KEMs.** A component KEM is three operators:

- a key-generation distribution;
- an encapsulation distribution for each public key;
- a decapsulation function `sk -> ct -> key option`.

The distributions may be sub-distributions. A key generation or
encapsulation that fails, as the Go DHKEM's does on a seed that is zero or
not below the group order, is a run that produces nothing. Every lemma
except `xor_attack` holds without assuming any KEM distribution is
lossless. ML-KEM and the hashed ElGamal DHKEM of `kem/dhkem.go` both fit
this model: neither keeps state, and both decapsulate deterministically.

Nothing in the proofs assumes what decapsulation does with a ciphertext it
did not produce. ML-KEM returns a pseudorandom key (implicit rejection); the
DHKEM returns an error on a point that does not parse. Both are covered.

**The security notions.** The KEM games come from the standard library's
`KeyEncapsulationMechanisms` theory. The game is `IND_CCA_P` with the
provided bit: the modern single-stage IND-CCA game with one key pair and
one challenge. Its decapsulation oracle, `O_CCA2_Default`, refuses exactly
the challenge ciphertext. Advantage is `|Pr[main(false)] - Pr[main(true)]|`,
with the random key uniform on 256-bit words. The PRF game is the library's
`PRF` theory: the keyed function against a lazily sampled random function,
with the key uniform on 256-bit words.

**The combiner.** Shared secrets are 256-bit words (`SharedSecretSize` is
32). The combiner is

```text
comb ss1 ss2 c = F ss1 (in1 c) XOR F ss2 (in2 c)
```

where `F` is the PRF and `in1` and `in2` are arbitrary functions from the
joint ciphertext to the PRF's input type, `int * (ct1 * ct2)`. Hybrid
decapsulation fails if either half fails, as `Decapsulate` does.

The lemma for the first half assumes only `in1_sep`: two ciphertexts with
the same first half but different second halves get different `in1`.
`in2_sep` is the same condition for the second half. Combiner.ec defines
two instances and proves they meet both conditions:

- `go_in1 c = (1, c)` and `go_in2 c = (2, c)`. This is the Go combiner: both ciphertexts in both PRF inputs, with an index. Proven by `go_in1_sep` and `go_in2_sep`.
- `cross_in1 c = (1, (_, c2))` and `cross_in2 c = (2, (c1, _))`. This is Stainton's form, where each PRF sees only the other half's ciphertext. Proven by `cross_in1_sep` and `cross_in2_sep`.

As with `F` standing for HMAC, reading a lemma as a statement about the Go
combiner means substituting a concrete function for the abstract operator.
That substitution was not carried out as an EasyCrypt clone.

**What is abstracted.** The label `"pq-sphinx/hybrid/" || name` is a
constant prefix of every PRF input, so it is folded into `F`. The PRF
assumption is therefore about the function `HMAC-SHA256(k, label || .)`,
which is what the code computes.

The code's joint ciphertext is the byte string `ct1 || ct2`; the model uses
a pair. Each half has a fixed length, and `Decapsulate` rejects any other
total length before it touches a key, so the string and the pair determine
each other. That is argued from the code, not modelled.

Public keys are honest pairs; parsing is not modelled.

## What is proven

| Lemma | File | Hypotheses | Bound on the hybrid's IND-CCA advantage |
|---|---|---|---|
| `hybrid_cca_first` | `HybridFirst.ec` | `in1_sep`; `dec1_correct`: the first KEM is perfectly correct | `Adv_cca(K1, B1(RealKey, A)) + Adv_cca(K1, B1(RandKey, A)) + Adv_prf(C1(RealKey, A)) + Adv_prf(C1(RandKey, A))` |
| `hybrid_cca_first_delta` | `HybridFirst.ec` | `in1_sep`; `A_ll`: the adversary terminates when its oracle does | the same plus `2 * Pr[Correctness(K1) fails]` |
| `hybrid_cca_second` | `HybridSecond.ec` | `in2_sep`; `dec2_correct` | the same four terms with `K2`, `B2`, `C2` |
| `hybrid_cca_second_delta` | `HybridSecond.ec` | `in2_sep`; `A_ll` | the same plus `2 * Pr[Correctness(K2) fails]` |
| `xor_attack` | `XorAttack.ec` | see the negative controls below | advantage exactly `1 - 1/2^256` for one adversary |

Every lemma also carries the usual memory restriction: the adversary
cannot read or write the global variables of the games or the reductions.
`Correctness(K)` is the library's correctness game: generate keys,
encapsulate, decapsulate, and fail if the key does not come back.

The proofs of the `_delta` lemmas use a hypothesis `M_ll`: the mode that
hands the adversary its key terminates. It lives inside an inner section,
so it is not a premise of any lemma above. The `_delta` proofs discharge it
for both modes (`real_ll` and `rand_ll`).

The statement of `hybrid_cca_first`, as EasyCrypt prints it, is in
`expected/HybridFirst.txt`; the others are beside it.

**How the proof goes.** Each direction is a chain of exact game equalities
with two assumption steps. `M` is either mode of handing the adversary its
key: `RealKey` returns the real key and `RandKey` a fresh uniform one. With
the first half as the secure one:

| Lemma | Step | How |
|---|---|---|
| `Hyb_real`, `Hyb_rand` | The library's game with bit `b` is the game `HG(M)`. | Reordering samples. |
| `hop_kem` | `HG(M)` is the first KEM's game with the real key, against `B1(M)`. | `B1` makes the second half itself and asks its own oracle for the first. At the challenge's first ciphertext, which its oracle refuses, it uses the key it was given. That is exact only if this key decapsulates back to itself, which is `dec1_correct`. |
| `hop_prf` | The first KEM's game with a random key, against `B1(M)`, is the real PRF game against `C1(M)`. | `C1` makes both halves and asks the PRF oracle wherever the first secret is the challenge's. |
| `hop_rf` | With a random function, `RealKey` and `RandKey` give the same game. | The challenge key is the random function at `in1 c*` XORed with a value the reduction computes. A query `c` reaches the function only when `c` shares the first half with `c*`. The oracle refuses `c*` itself, and `in1_sep` makes `in1 c` differ from `in1 c*`, so the challenge point is never read again and the key is uniform. |
| `kem1_upto`, `bad1_corr`, `kem1_close` | `hop_kem` with a failure rate. | An up-to-bad step. The games agree unless the challenge's first ciphertext fails to decapsulate to its key. That event is fixed before the adversary runs. Its probability is at most the correctness game's, through `CorrX1`: the correctness game followed by the second half's sampling, which can only lose runs (`corrX1_le`). |

The reductions' resources are read off their code; EasyCrypt checks
nothing about them here. Each reduction runs the adversary once. `B1`
answers each decapsulation query with at most one query to its own oracle.
`C1` makes one PRF query for the challenge and at most one per
decapsulation query.

## Findings about the instantiation

**Stainton's combiner is secure too.** His Algorithm 16 feeds each PRF the
other half's ciphertext only. Its input functions meet `in1_sep` and
`in2_sep` (`cross_in1_sep`, `cross_in2_sep`), so all four target lemmas
cover it under the same assumptions as the Go combiner. What matters is
that the secure half's PRF sees the other half's ciphertext; its own
ciphertext is not needed. Without the other half's ciphertext the
combiner is broken (`xor_attack`).

**The split-key PRF notion is not needed.** The plan was to prove, or take
as a named axiom, that `F(k1, 1 || x) XOR F(k2, 2 || x)` is a split-key PRF
in the sense of Giacon, Heuer and Poettering, and then apply their theorem.
The proof does neither: it reduces the hybrid directly to the plain PRF
security of `F` under one uniform key.

That route is shorter, and it avoids a trap. Suppose a split-key PRF game
lets the adversary choose the other key afresh for each query. Then the
XOR of two PRF calls fails it: two queries on the same `x`, with other
keys `k2` and `k2'`, return values whose XOR is
`F(k2, 2 || x) XOR F(k2', 2 || x)`, and the adversary can compute that. In
the KEM game this cannot happen, because the other half's key is a
function of the ciphertext. Whether the paper's definition is the one that
fails was not checked, because the paper could not be fetched (see below).

**Index byte and label.** The proof in this model uses neither. The lemmas
hold for any `in1` and `in2` meeting the separation conditions, including
`in1 = in2`, so the index never enters. The label is a constant prefix
folded into `F`.

That is a statement about this model only. The model has two independent
key pairs whose halves have distinct types. It says nothing about:

- related keys;
- the same KEM used on both sides with a reused key;
- keys chosen by the adversary.

Whether the index or the label matters in any of those settings was not
examined.

**Implicit rejection.** ML-KEM's pseudorandom key on an invalid ciphertext
is covered, because no step assumes decapsulation fails. The second half's
secret at a mauled second ciphertext is whatever `dec2` returns. The
reduction computes it itself, or gets it from its own oracle.

**Decapsulation failure.** ML-KEM is not perfectly correct, and it is the
second half of every hybrid `kem/hybrid.go` defines. So `hybrid_cca_second`
with `dec2_correct` does not apply to those hybrids as they are;
`hybrid_cca_second_delta` does, with an extra term of twice ML-KEM's failure
probability.

For the first half, a DHKEM, perfect correctness holds given the group
laws. `KemDH.lean` in the [Lean model](../lean/README.md) proves that for
hashed ElGamal over an abstract group, which is what `dec1_correct` asks
for.

**Seed rejection.** The Go DHKEM's `DeriveKeyPair` and `Encapsulate` reject
some seeds, so its key generation and encapsulation are sub-distributions.
The `_delta` lemmas assume nothing about losslessness, so they cover this
directly; a rejected seed is a run that ends without output. ML-KEM's
distributions do not fail. The two perfect-correctness lemmas never
assumed losslessness.

**The classical half.** `hybrid_cca_first` reduces the hybrid to the DHKEM's
IND-CCA security, and that security is not proven anywhere in this
repository; the [hybrids page](../../wiki/concepts/hybrid-kems.md) says so.
Suppose a classical adversary breaks ML-KEM. Then the claim that the hybrid
still resists that adversary is exactly as strong as the unproven claim
that the hashed ElGamal DHKEM is IND-CCA.

**Classical adversaries only.** EasyCrypt reasons about classical
probabilistic programs, so every lemma here is about classical adversaries.
Issue <https://github.com/Roasbeef/pq-sphinx/issues/1> asks whether the
combiner's proof holds in the quantum random oracle model.

The proof here uses no random oracle at all. HMAC-SHA256 is assumed to be a
PRF, which is a standard-model assumption. The only random function is the
one the PRF game introduces, and only the reductions query it.

What follows is argued, not checked. A version for quantum adversaries
would need:

1. The component KEM's IND-CCA security against quantum adversaries. For ML-KEM that is itself a quantum random oracle model result about its hashes.
2. HMAC-SHA256 to be a PRF against quantum adversaries that make classical queries. The PRF key is secret, so the adversary never evaluates the function itself.
3. The reductions to stay valid. That is plausible: each runs the adversary once, straight through, without rewinding, and answers classical decapsulation queries.

Checking this would need a tool with a quantum program logic, such as qRHL
or EasyPQC. EasyCrypt cannot do it.

## Negative controls

`xor_attack` in `XorAttack.ec` replaces the combiner with
`p1(ss1, ct1) XOR p2(ss2, ct2)`, for arbitrary functions `p1` and `p2` of
one secret and that half's own ciphertext. Three combiners are instances:

- plain `ss1 XOR ss2`;
- the Go combiner with the ciphertext removed from the PRF input;
- each PRF seeing only its own half's ciphertext, `F(ss1, c1) XOR F(ss2, c2)`.

None of them meets `in1_sep`; `own_in1_not_sep` in `Combiner.ec` shows this
for the third.

The lemma exhibits an adversary whose IND-CCA advantage is exactly
`1 - 1/2^256`. Its hypotheses are:

- the second KEM's key is a public function `g` of its ciphertext (`dec2_pub`, `enc2_pub`);
- some `flip` gives a different second ciphertext (`flip_ne`);
- the first KEM is perfectly correct (`dec1_correct`);
- all four KEM distributions are lossless.

Nothing is assumed about the first KEM's security. The first KEM can be
IND-CCA secure, and the hybrid is still broken.

The hypotheses can all hold at once. Take a second KEM whose ciphertexts
are uniformly chosen bits, with `g` any function of the bit and `flip`
negation, and a first KEM that is perfectly correct, such as hashed
ElGamal. That instance is argued here, not built in EasyCrypt.

**How the attack works.** The adversary asks to decapsulate the challenge
with only its second half changed, `(c1*, flip c2*)`. That is a different
ciphertext, so the oracle answers. The answer is
`p1(ss1*, c1*) XOR p2(g(c2'), c2')`, from which the adversary recovers
`p1(ss1*, c1*)` and then the real key.

This is where the positive proof breaks. In `hop_rf` the same query
reaches the random function at `in1 (c1*, c2')`, which `in1_sep` makes a
fresh point. Without the second ciphertext in the first input, the query
reaches the challenge's own point, and the step that makes the challenge
key uniform no longer holds.

## The paper

The brief asked for the Giacon, Heuer and Poettering paper ("KEM
Combiners", ePrint 2018/024) to be read for three things: its split-key PRF
definition, its theorem, and the lemma about the XOR of PRFs. On
2026-12-08 the ePrint PDF returned a bot-check page instead of the paper,
and the publisher's copy redirected to a sign-in page, so the paper was not
read.

No theorem or lemma number from it is cited here, and nothing in this
development depends on it. The proof is direct, and its assumptions are
the IND-CCA security of one component KEM and the PRF security of `F`. The
ePrint abstract did load. It describes black-box combiners that are CCA
secure if at least one ingredient KEM is, some of them under standard
assumptions.

## Revisions

These changes followed an independent audit:

- The PRF inputs became the abstract `in1` and `in2` with separation hypotheses, which covers Stainton's combiner.
- The `_delta` lemmas lost their losslessness hypotheses (`kg1_ll`, `enc1_ll`, `kg2_ll`, `enc2_ll`). Their bounds are unchanged.
- `xor_attack` was generalised to own-ciphertext combiners.

Every target lemma gained `in1_sep` or `in2_sep` as a premise. For the Go
combiner these are proven (`go_in1_sep`, `go_in2_sep`).

## Not done

- **Multi-challenge and multi-user security.** See the scope note at the top.
- **Resource accounting in EasyCrypt.** The query counts above are read off the code.
- **The DHKEM's IND-CCA security and a bound on ML-KEM's failure probability.** Both are inputs to the lemmas, not results.
- **The Go and cross instances as EasyCrypt clones.** The instances are substitutions for abstract operators, argued and not mechanized.
- **Nesting.** The hybrid is itself a KEM of the kind modelled, so a nested hybrid is in principle an instance of these lemmas. That instantiation was not carried out.
- **Quantum adversaries.** See above.
