# The hybrid combiner's IND-CCA reduction in Lean, over VCV-io

This directory holds a machine-checked proof, in Lean 4 over the
[VCV-io](https://github.com/Verified-zkEVM/VCV-io) library, of one statement
about the hybrid KEM in [`kem/hybrid.go`](../../../kem/hybrid.go): an abstract
model of the hybrid is IND-CCA if either one of its two halves is IND-CCA and
the keyed function applied to that half's secret is a PRF. The proof is
complete for that statement, with no `sorry` and no added axiom, and the
bound is explicit. It is a fragment of what one would want in four ways,
each described below: it is about a Lean model and not the Go code, the
assumptions on the KEMs and on HMAC are hypotheses and not results, it is in
the standard model with classical adversaries only, and it accounts for no
running time or query count. Nothing here proves pq-sphinx secure.

It is a separate lake project from [`../lean`](../lean/README.md) because it
depends on Mathlib and VCV-io. `make check` and `make lean` do not build it.

## What is machine checked

The four headline theorems are in
[`PqSphinxHybrid/Main.lean`](PqSphinxHybrid/Main.lean).

| Theorem | Statement |
| --- | --- |
| `hybrid_ind_cca_left` | The hybrid with core function `op (F k₁ (inp c)) (g k₂ c)` is IND-CCA if the first KEM is and `F` is a PRF. |
| `hybrid_ind_cca_right` | The hybrid with core function `op (g k₁ c) (F k₂ (inp c))` is IND-CCA if the second KEM is and `F` is a PRF. |
| `splitKey_ind_cca_left` | The first statement for the core function `op (F₁ k₁ (in₁ c)) (F₂ k₂ (in₂ c))`, the shape of the Go code. |
| `splitKey_ind_cca_right` | The second statement for the same core function. |

Here `c` is the pair of the two halves' ciphertexts, `k₁` and `k₂` are the
two halves' shared secrets, and the hybrid's shared secret is the core
function applied to them. In the Go code `F₁` and `F₂` are HMAC-SHA256, `in₁`
and `in₂` are the label, an index byte and both ciphertexts, and `op` is
bytewise XOR.

The bound of `hybrid_ind_cca_left`, for every adversary `A` against the
hybrid, is

```text
Adv_hybrid(A) ≤   δ₁ + Adv_kem₁(redB true A)  + Adv_prf(advD true A)
                + δ₁ + Adv_kem₁(redB false A) + Adv_prf(advD false A)
```

where `δ₁` is `corrError kem₁`, the probability that VCV-io's correctness
experiment for the first KEM fails. `redB true A` and `redB false A` are two
explicit IND-CCA adversaries against the first KEM, defined in
[`KemHop.lean`](PqSphinxHybrid/KemHop.lean). `advD true A` and `advD false A`
are two explicit PRF distinguishers, defined in
[`PrfHop.lean`](PqSphinxHybrid/PrfHop.lean). The right-hand theorem has the
same bound with `kem₂`, `redBR` and `advDR`, defined in
[`Right.lean`](PqSphinxHybrid/Right.lean). All three advantages are in the
same unit, the distance between the probabilities of the adversary answering
`true` in the two experiments.

The definitions of a KEM, the IND-CCA game, its advantage, a PRF, and the
real and ideal PRF experiments are VCV-io's own: `KEMScheme`,
`KEMScheme.IND_CCA_Game`, `KEMScheme.IND_CCA_Advantage`,
`KEMScheme.correctnessExperiment`, `PRFScheme`, `PRFScheme.prfAdvantage`. The
game is real-or-random with a hidden bit. The decapsulation oracle is
unrestricted before the challenge and refuses the challenge ciphertext after
it. The ideal PRF experiment is a lazily sampled random function.

### The assumptions, by name

Each theorem has four hypotheses. They are stated here for the left theorem.

| Hypothesis | What it says |
| --- | --- |
| `hkey : prf.UniformKey` | The PRF's key generation is a uniform draw from the first KEM's shared-secret type. |
| `hdet : ∀ sk c, kem₁.decaps sk c = pure (dec sk c)` | The first KEM's decapsulation is a function of the secret key and the ciphertext. |
| `hinj : Function.Injective inp` | The PRF input determines the pair of ciphertexts. |
| `hop : ∀ m, Function.Bijective fun y => op y m` | For a fixed other argument, `op` is a bijection in the PRF output. |

`xor_bijective_left` and `xor_bijective_right` prove `hop` for XOR on
fixed-length bit strings. Nothing is assumed of the other half: its KEM may
be broken or incorrect, and its function `g` is arbitrary.

The IND-CCA security of the secure half and the PRF security of `F` are not
hypotheses. They appear as the advantage terms on the right of the bound, so
the theorem is a reduction: it holds for every KEM and every keyed function,
and it says something useful when those terms are small.

### Axioms

`lake env lean Axioms.lean` prints, copied from its output:

```text
'PqSphinxHybrid.hybrid_ind_cca_left' depends on axioms: [propext, Classical.choice, Quot.sound]
'PqSphinxHybrid.hybrid_ind_cca_right' depends on axioms: [propext, Classical.choice, Quot.sound]
'PqSphinxHybrid.splitKey_ind_cca_left' depends on axioms: [propext, Classical.choice, Quot.sound]
'PqSphinxHybrid.splitKey_ind_cca_right' depends on axioms: [propext, Classical.choice, Quot.sound]
```

These are the three axioms of Lean's standard classical logic. There is no
`sorry`, `admit` or declared axiom in this directory.

### How the proof goes

The argument for the first half has four steps, and the second half mirrors
it.

The first step changes the decapsulation oracle so that a query whose first
half is the challenge's first half is answered from the challenge secret
instead of by decapsulating. The two experiments differ only when the first
KEM fails to decapsulate its own honest ciphertext, which costs `δ₁`
(`hybExp_decaps_boolDist_le`, using VCV-io's disagreement lemma).

The second step observes that the changed experiment is exactly the first
KEM's real experiment against `redB`, which generates the second key pair
itself and asks its own oracle only for first halves other than the
challenge's (`gameB_true_evalDistEq`). Replacing the real secret by a uniform
one costs `Adv_kem₁(redB β A)`.

The third step observes that the experiment with a uniform first secret is
the real PRF experiment against `advD` (`real_evalDistEq`). Replacing `F` by
a random function costs `Adv_prf(advD β A)`.

The fourth step shows that with a random function the experiment does not
depend on the hidden bit (`ideal_evalDistEq`). The secret given to the
adversary is `op y m`, where `y` is the random function's value at the
challenge input. The oracle never asks the random function for that input
again, because `inp` is injective and the challenge is refused. So `y` is
uniform and independent of everything else, and since `op` is a bijection in
`y` so is the secret.

## What this says about the split-key PRF notion

The Go code calls its core function a split-key PRF. Two questions follow:
which split-key notion the security proof needs, and whether the XOR of two
HMACs meets it. The mechanized proof does not go
through a split-key PRF definition at all. It uses the ordinary PRF security
of the secure half's keyed function directly, and of `op` only that it is a
bijection in that function's output. The step from "PRF, combined with
anything by a bijection" to "pseudorandom in the secure half's key whatever
the other key is" is the fourth step above, inlined. So the answer for this
construction is: the PRF assumption on HMAC under a uniform key is enough,
and no separate split-key assumption is needed. A standalone split-key PRF
definition, and a proof that the XOR construction meets it, was not
formalized.

The source the Go code cites for the combiner, Giacon, Heuer and Poettering,
"KEM Combiners" (PKC 2018), could not be fetched while this was written (the
ePrint server refused the request). The comparison above is therefore to the
construction as the Go code implements it, not to the paper's statement, and
nothing here was checked against the paper's text.

## Findings about the Go construction

These are consequences of the hypotheses the proof did and did not need.
They are observations about the model. The correspondence to the Go code is
by reading, not by a checked link.

**The label and the index byte.** The proof needs the PRF input to determine
both ciphertexts (`hinj`), and nothing else of it. The label and the index
byte do not appear in the argument. This is because each theorem assumes
nothing of the other half, so the two PRF instances need not be kept apart
for this statement: the other half's function may be anything, including a
function of the same input. The index byte may matter for a stronger
statement or for a different proof. It is not needed for either-half
IND-CCA in this model.

**Both ciphertexts in both PRF inputs.** This is needed. If the secure
half's PRF input left out the other half's ciphertext, `hinj` would fail, and
the fourth step would fail with it: an adversary could change the other half
of the challenge, submit the result, and learn a value computed from the
same PRF output as the challenge secret.

**Ciphertext encoding.** The model's hybrid ciphertext is a pair, and the Go
ciphertext is a concatenation. The concatenation determines the pair because
each scheme's ciphertext has a fixed length, which `Decapsulate` checks.
That argument is prose. The model does not contain the byte encoding.

**Deterministic decapsulation.** `hdet` asks that the secure half's
decapsulation be a function. The Go `Decapsulate` implementations take no
randomness, so they meet it by reading. A randomized decapsulation is outside
the theorem.

**Implicit rejection.** ML-KEM returns a pseudorandom secret on an invalid
ciphertext instead of an error. The theorem covers this without change. A
decapsulation that never returns `none` is a function like any other, and
the proof treats a rejection and a returned secret alike. What implicit
rejection does to ML-KEM's own IND-CCA advantage is inside the `Adv_kem` term
and is not examined here.

**Decapsulation failure.** A KEM with a nonzero failure rate, such as
ML-KEM, is covered. The failure probability enters the bound as `δ`, twice,
for the secure half only. The other half's failures cost nothing.

**Key derivation from seeds.** The model's key generation and encapsulation
are probabilistic computations. The Go code derives keys and encapsulations
from seeds. The model corresponds to the Go code run on uniform, independent
seeds for the two halves. A hybrid seed that is not uniform, or halves whose
seeds are related, is outside the theorem.

**The secret must be the PRF key, and uniform.** The IND-CCA game replaces
the real secret by a uniform element of the KEM's shared-secret type, and
`hkey` asks that this be the PRF's key distribution. For the Go code that is
the assumption that HMAC-SHA256 is a PRF under a uniform 32-byte key.

**The classical half.** The classical half is a DHKEM whose IND-CCA security
is not proven in this repository. `hybrid_ind_cca_left` applied to it gives a
bound in terms of that unproven advantage. It does not establish it. The
theorem that needs nothing of the classical half is `hybrid_ind_cca_right`,
which bounds the hybrid by the second half alone.

## What is not proven

**The Go code.** The theorems are about a Lean model written by hand to
mirror `kem/hybrid.go`. No tool checks that the Go code implements the
model. HMAC-SHA256, the byte layout, and the concrete KEMs are not modeled.

**The KEMs and the PRF.** The IND-CCA security of ML-KEM or of the DHKEM, and
the PRF security of HMAC-SHA256, are not proven and are not assumed to hold.
They are terms in the bound.

**The random oracle model, classical or quantum.** The KEMs here are
`KEMScheme ProbComp`: they have access to uniform sampling and to no other
oracle. The usual IND-CCA proofs for ML-KEM and for DHKEM are in the random
oracle model, where the KEM and the adversary share a hash oracle, and these
theorems do not cover a KEM of that kind. VCV-io's `KEMScheme` is generic in
the oracle set, so stating the theorems over a shared oracle looks like more
work in the same framework and not a limit of it. That was not attempted, for
lack of time. The quantum random oracle model is a different matter. The
adversaries here are classical computations making classical queries, and
the result says nothing about an adversary with quantum access to a hash
function or about any quantum adversary. This does not address
[issue 1](https://github.com/Roasbeef/pq-sphinx/issues/1). Whether VCV-io or
its dependencies can express quantum queries was not examined.

**Cost.** The theorems hold for every adversary, with no bound on running
time or queries, and the reductions are explicit definitions. One can read
from them that `redB` asks its oracle at most as many queries as `A` does,
and that `advD` asks the function one query more than `A` asks after the
challenge. Neither count is machine checked.

**A split-key PRF definition.** As said above, none was formalized.

**Non-vacuity.** No concrete KEM and PRF are instantiated to show the
hypotheses hold together for some scheme. `hkey` holds by construction for
VCV-io's own PRF examples, `hdet` holds for any KEM whose `decaps` is
written with `pure`, and `hop` is proven for XOR, but no instance is built
and checked.

## Versions, cost and how to run

| Item | Value |
| --- | --- |
| VCV-io commit | `3bfc878317f0c86d485914776f66ea20d9904870` |
| Lean toolchain | `leanprover/lean4:v4.36.0` |
| Mathlib | the revision VCV-io pins, recorded in `lake-manifest.json` |

```sh
make vcvio
```

runs, in this directory, `lake exe cache get`, `lake build` and
`lake env lean Axioms.lean`. It needs `elan` and network access the first
time.

The following were measured on the first build, on the machine this was
written on, with the Mathlib build cache already present in elan's cache
directory. `lake update` took 2 minutes 30 seconds of wall time, most of it
decompressing 9116 cached Mathlib files. `lake build` then took 2 minutes 18
seconds for 5840 jobs, almost all of it the VCV-io modules this project
imports, which have no prebuilt cache. The `.lake` directory is 7.6G, of
which Mathlib is 6.9G and VCV-io 206M. A machine without the Mathlib cache
would also download it, which was not measured. Rebuilding only this
project's six files takes about eleven seconds.

## Files

| File | Contents |
| --- | --- |
| `PqSphinxHybrid/Handlers.lean` | Lemmas about running a computation against an oracle implementation. |
| `PqSphinxHybrid/Defs.lean` | The hybrid KEM, the fixed-bit IND-CCA experiment, and the identical-until-bad lemma. |
| `PqSphinxHybrid/KemHop.lean` | The correctness step and the reduction `redB` to the first KEM. |
| `PqSphinxHybrid/PrfHop.lean` | The distinguisher `advD` and the PRF step for the first half. |
| `PqSphinxHybrid/Right.lean` | Both steps again for the second half. |
| `PqSphinxHybrid/Main.lean` | The headline theorems. |
| `Axioms.lean` | Prints the axioms of the headline theorems. |
